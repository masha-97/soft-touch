import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation

/// Thread-safe snapshot of settings read on the high-priority Multitouch callback thread.
private struct EngineConfigSnapshot {
    var isEnabled: Bool = true
    var lightClickEnabled: Bool = true
    var silentClick: Bool = false
    var pressureThreshold: Double = 105
    var hapticStrength: Double = 0.42
    var isPopoverVisible: Bool = false
}

/// Core Force Touch & Haptic engine for Soft Touch.
final class SoftTouchEngine: ObservableObject {
    static var activeInstance: SoftTouchEngine?

    // MARK: - Published UI State (updated only on MainActor)
    @Published private(set) var hardwareInfo: TrackpadHardwareInfo = .fallback
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var activeContacts: [TouchContact] = []
    @Published private(set) var currentPressure: Double = 0
    @Published private(set) var isClickEngaged: Bool = false
    @Published private(set) var ripples: [HapticRipple] = []
    @Published private(set) var hasAccessibilityPermission: Bool = AXIsProcessTrusted()

    // MARK: - Internal State
    private let bridge = MultitouchBridge.shared
    private let settings: TrackpadSettings
    private var cancellables = Set<AnyCancellable>()

    private var retainedDevices: [AnyObject] = []
    private var deviceRefs: [MTDeviceRef] = []
    private var actuators: [MTActuatorRef] = []

    private let stateLock = NSLock()
    private var config = EngineConfigSnapshot()

    // Multitouch callback thread state (single producer)
    private var clickActive = false
    private var clickIsRightButton = false
    private var lastUIUpdateTime: CFTimeInterval = 0
    private var systemClickMonitor: Any?

    init(settings: TrackpadSettings) {
        self.settings = settings
        SoftTouchEngine.activeInstance = self
        bindSettings()
        syncConfigFromSettings()
    }

    deinit {
        stop()
    }

    // MARK: - Lifecycle

    func start() {
        stop()
        refreshAccessibilityPermission()

        guard bridge.isAvailable else {
            isConnected = false
            return
        }

        let devices = bridge.connectedDevices()
        guard !devices.isEmpty else {
            isConnected = false
            return
        }

        // Prefer built-in Force Touch trackpad for hardware metadata display
        if let primary = devices.first(where: { $0.info.isBuiltIn && $0.info.supportsForce }) ?? devices.first {
            hardwareInfo = primary.info
        }

        for entry in devices {
            retainedDevices.append(entry.object)
            deviceRefs.append(entry.ref)

            if entry.info.supportsActuation || entry.info.supportsForce {
                if let actuator = bridge.createAndOpenActuator(for: entry.info.deviceID) {
                    actuators.append(actuator)
                }
            }

            bridge.registerCallback(softTouchFrameCallback, on: entry.ref)
            bridge.startDevice(entry.ref)
        }

        isConnected = true
        applySystemSuppressionState()
        installSystemClickMonitor()
    }

    func stop() {
        removeSystemClickMonitor()
        restoreSystemDefaults()

        for dev in deviceRefs {
            bridge.unregisterCallback(softTouchFrameCallback, on: dev)
            bridge.stopDevice(dev)
        }
        for actuator in actuators {
            bridge.closeActuator(actuator)
        }

        retainedDevices.removeAll()
        deviceRefs.removeAll()
        actuators.removeAll()
        isConnected = false
    }

    /// Always called on quit / disable / standard preset so macOS trackpad never gets stuck silent.
    func restoreSystemDefaults() {
        for actuator in actuators {
            bridge.setSystemActuationsEnabled(true, on: actuator)
        }
        for dev in deviceRefs {
            bridge.setSystemForceResponseEnabled(true, on: dev)
        }
        if clickActive {
            releaseSynthesizedClickIfNeeded()
        }
    }

    func setPopoverVisible(_ visible: Bool) {
        stateLock.lock()
        config.isPopoverVisible = visible
        stateLock.unlock()

        if visible {
            refreshAccessibilityPermission()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.activeContacts = []
                self?.currentPressure = 0
            }
        }
    }

    func refreshAccessibilityPermission() {
        let trusted = AXIsProcessTrusted()
        if Thread.isMainThread {
            hasAccessibilityPermission = trusted
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.hasAccessibilityPermission = trusted
            }
        }
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshAccessibilityPermission()
        }
    }

    /// Lets the user audition the current haptic feel by clicking on the 1:1 visual trackpad.
    func triggerPreviewPulse(at normalizedPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        let silent = settings.silentClick
        let strength = settings.hapticStrength
        if !silent && strength > 0.01 {
            fireHaptic(strength: strength)
        }
        emitRipple(x: normalizedPoint.x, y: normalizedPoint.y, strength: silent ? 0.25 : max(0.25, strength), isSilent: silent)
    }

    // MARK: - Settings Binding

    private func bindSettings() {
        Publishers.CombineLatest4(
            settings.$isEnabled,
            settings.$lightClickEnabled,
            settings.$silentClick,
            Publishers.CombineLatest(settings.$pressureThreshold, settings.$hapticStrength)
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _, _, _ in
            guard let self else { return }
            self.syncConfigFromSettings()
            self.applySystemSuppressionState()
        }
        .store(in: &cancellables)
    }

    private func syncConfigFromSettings() {
        stateLock.lock()
        config.isEnabled = settings.isEnabled
        config.lightClickEnabled = settings.lightClickEnabled
        config.silentClick = settings.silentClick
        config.pressureThreshold = settings.pressureThreshold
        config.hapticStrength = settings.hapticStrength
        stateLock.unlock()
    }

    private func applySystemSuppressionState() {
        guard isConnected else { return }
        let suppressSystemHaptic = settings.isEnabled && (settings.silentClick || settings.lightClickEnabled || settings.hapticStrength < 0.72)

        for actuator in actuators {
            bridge.setSystemActuationsEnabled(!suppressSystemHaptic, on: actuator)
        }
        // Keep system force response enabled unless custom light-click is active AND accessibility is granted
        let suppressForceResponse = settings.isEnabled && settings.lightClickEnabled && AXIsProcessTrusted()
        for dev in deviceRefs {
            bridge.setSystemForceResponseEnabled(!suppressForceResponse, on: dev)
        }
    }

    // MARK: - Multitouch Callback Handler (runs on MT thread)

    fileprivate func handleContactFrame(touchesPtr: UnsafeMutablePointer<MTTouch>?, count: Int32) {
        stateLock.lock()
        let cfg = config
        stateLock.unlock()

        let n = Int(max(0, count))
        var contacts: [TouchContact] = []
        contacts.reserveCapacity(n)

        var peakPressure: Double = 0
        var activeTouchCount = 0
        var avgX: Double = 0
        var avgY: Double = 0

        if let touchesPtr, n > 0 {
            for i in 0..<n {
                let t = touchesPtr[i]
                // State 3 = touching, 4 = active touch on surface
                guard t.state >= 3 && t.state <= 5 else { continue }

                // MultitouchSupport reports pressure/density; combine into a smooth 0..200 scale
                let rawForce = Double(max(t.pressure, t.density * 45.0, t.total * 32.0))
                let x = min(1.0, max(0.0, Double(t.normalized.position.x)))
                let y = min(1.0, max(0.0, 1.0 - Double(t.normalized.position.y)))

                activeTouchCount += 1
                avgX += x
                avgY += y
                if rawForce > peakPressure {
                    peakPressure = rawForce
                }

                if cfg.isPopoverVisible {
                    contacts.append(TouchContact(
                        id: t.identifier,
                        x: x,
                        y: y,
                        pressure: min(1.0, rawForce / 180.0),
                        size: Double(max(6.0, min(28.0, t.majorAxis * 1.6)))
                    ))
                }
            }
        }

        if activeTouchCount > 0 {
            avgX /= Double(activeTouchCount)
            avgY /= Double(activeTouchCount)
        }

        // Custom light-click state machine with hysteresis
        if cfg.isEnabled && cfg.lightClickEnabled && activeTouchCount >= 1 && activeTouchCount <= 2 {
            let engageThreshold = cfg.pressureThreshold
            let releaseThreshold = cfg.pressureThreshold * 0.70

            if !clickActive && peakPressure >= engageThreshold {
                clickActive = true
                clickIsRightButton = (activeTouchCount == 2)
                synthesizeMouseEvent(down: true, rightButton: clickIsRightButton)
                if !cfg.silentClick && cfg.hapticStrength > 0.01 {
                    fireHaptic(strength: cfg.hapticStrength)
                }
                if cfg.isPopoverVisible {
                    emitRipple(
                        x: avgX,
                        y: avgY,
                        strength: cfg.silentClick ? 0.25 : max(0.25, cfg.hapticStrength),
                        isSilent: cfg.silentClick
                    )
                }
            } else if clickActive && peakPressure <= releaseThreshold {
                clickActive = false
                synthesizeMouseEvent(down: false, rightButton: clickIsRightButton)
                if !cfg.silentClick && cfg.hapticStrength > 0.22 {
                    fireHaptic(strength: cfg.hapticStrength * 0.65)
                }
            }
        } else if clickActive {
            releaseSynthesizedClickIfNeeded()
        }

        // Throttled 60fps UI dispatch ONLY while popover is visible (zero idle CPU)
        if cfg.isPopoverVisible {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastUIUpdateTime >= 0.016 || activeTouchCount == 0 {
                lastUIUpdateTime = now
                let snapshotContacts = contacts
                let snapshotPressure = peakPressure
                let snapshotEngaged = clickActive
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.activeContacts = snapshotContacts
                    self.currentPressure = snapshotPressure
                    self.isClickEngaged = snapshotEngaged
                }
            }
        }
    }

    // MARK: - Haptic & CGEvent Synthesis

    private func fireHaptic(strength: Double) {
        // Map [0.01 ... 1.0] to Apple Taptic actuation IDs: 1 (whisper) -> 6 (firm)
        let clamped = min(1.0, max(0.01, strength))
        let actuationID: Int32
        switch clamped {
        case ..<0.20: actuationID = 1
        case ..<0.38: actuationID = 2
        case ..<0.55: actuationID = 3
        case ..<0.74: actuationID = 4
        case ..<0.90: actuationID = 5
        default:      actuationID = 6
        }

        var fired = false
        for actuator in actuators {
            if bridge.actuate(actuator, actuationID: actuationID) == 0 {
                fired = true
            }
        }
        if !fired {
            DispatchQueue.main.async {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
        }
    }

    private func synthesizeMouseEvent(down: Bool, rightButton: Bool) {
        guard AXIsProcessTrusted() else { return }
        guard let location = CGEvent(source: nil)?.location else { return }

        let eventType: CGEventType
        let button: CGMouseButton
        if rightButton {
            eventType = down ? .rightMouseDown : .rightMouseUp
            button = .right
        } else {
            eventType = down ? .leftMouseDown : .leftMouseUp
            button = .left
        }

        if let event = CGEvent(mouseEventSource: nil, mouseType: eventType, mouseCursorPosition: location, mouseButton: button) {
            event.post(tap: .cghidEventTap)
        }
    }

    private func releaseSynthesizedClickIfNeeded() {
        guard clickActive else { return }
        clickActive = false
        synthesizeMouseEvent(down: false, rightButton: clickIsRightButton)
    }

    private func installSystemClickMonitor() {
        removeSystemClickMonitor()
        systemClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self else { return }
            self.stateLock.lock()
            let cfg = self.config
            self.stateLock.unlock()

            // When Light Click interception is OFF, supply custom gentle haptic for native macOS clicks
            guard cfg.isEnabled && !cfg.lightClickEnabled else { return }
            if !cfg.silentClick && cfg.hapticStrength > 0.01 {
                self.fireHaptic(strength: cfg.hapticStrength)
            }
            if cfg.isPopoverVisible {
                self.emitRipple(x: 0.5, y: 0.5, strength: cfg.silentClick ? 0.25 : max(0.25, cfg.hapticStrength), isSilent: cfg.silentClick)
            }
        }
    }

    private func removeSystemClickMonitor() {
        if let monitor = systemClickMonitor {
            NSEvent.removeMonitor(monitor)
            systemClickMonitor = nil
        }
    }

    private func emitRipple(x: Double, y: Double, strength: Double, isSilent: Bool) {
        let ripple = HapticRipple(x: x, y: y, strength: strength, isSilent: isSilent)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.ripples.append(ripple)
            if self.ripples.count > 6 {
                self.ripples.removeFirst(self.ripples.count - 6)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) { [weak self] in
                self?.ripples.removeAll { $0.id == ripple.id }
            }
        }
    }
}

private let softTouchFrameCallback: MTContactCallback = { _, touchesRaw, count, _, _ in
    let touchesPtr = touchesRaw?.assumingMemoryBound(to: MTTouch.self)
    SoftTouchEngine.activeInstance?.handleContactFrame(touchesPtr: touchesPtr, count: count)
    return 0
}

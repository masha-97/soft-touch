import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation

/// Thread-safe snapshot of settings read on high-priority HID/Multitouch threads.
private struct EngineConfigSnapshot {
    var isEnabled: Bool = true
    var lightClickEnabled: Bool = false
    var silentClick: Bool = false
    var pressureThreshold: Double = 125
    var hapticStrength: Double = 0.082
    var isPopoverVisible: Bool = false
    var isScaleMode: Bool = false
}

/// Core Force Touch & Haptic engine for Soft Touch.
final class SoftTouchEngine: ObservableObject {
    static var activeInstance: SoftTouchEngine?

    // MARK: - Published UI State (updated only on MainActor)
    @Published private(set) var hardwareInfo: TrackpadHardwareInfo = .fallback
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var activeContacts: [TouchContact] = []
    @Published private(set) var currentPressure: Double = 0
    @Published private(set) var rawGrams: Double = 0
    @Published private(set) var hasScaleContact: Bool = false
    @Published private(set) var isClickEngaged: Bool = false
    @Published private(set) var ripples: [HapticRipple] = []
    @Published private(set) var hasAccessibilityPermission: Bool = AXIsProcessTrusted()

    // MARK: - Internal State
    private let bridge = MultitouchBridge.shared
    private let settings: TrackpadSettings
    private var cancellables = Set<AnyCancellable>()

    private var retainedDevices: [AnyObject] = []
    private var deviceRefs: [MTDeviceRef] = []
    private var dedicatedActuatorDevice: MTDeviceRef?
    private var dedicatedActuator: MTActuatorRef?

    private let stateLock = NSLock()
    private var config = EngineConfigSnapshot()
    private var permissionPollTimer: Timer?

    // Multitouch callback thread state (single producer)
    private var clickActive = false
    private var clickIsRightButton = false
    private var lastUIUpdateTime: CFTimeInterval = 0
    private var lastContactX: Double = 0.5
    private var lastContactY: Double = 0.5

    // Zero-latency CGEventTap on dedicated high-priority runloop thread
    private var eventTap: CFMachPort?
    private var eventTapRunLoop: CFRunLoop?
    private var fallbackGlobalMonitor: Any?
    private var fallbackLocalMonitor: Any?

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

        if let primary = devices.first(where: { $0.info.isBuiltIn && $0.info.supportsForce }) ?? devices.first {
            hardwareInfo = primary.info
        }

        if let pair = bridge.openDefaultActuator() {
            dedicatedActuatorDevice = pair.device
            dedicatedActuator = pair.actuator
        }

        for entry in devices {
            retainedDevices.append(entry.object)
            deviceRefs.append(entry.ref)

            bridge.registerCallback(softTouchFrameCallback, on: entry.ref)
            bridge.startDevice(entry.ref)
        }

        isConnected = true
        applySystemSuppressionState()
        installLowLatencyClickTap()
        startPermissionPollingIfNeeded()
    }

    func stop() {
        stopPermissionPolling()
        removeLowLatencyClickTap()
        restoreSystemDefaults()

        for dev in deviceRefs {
            bridge.unregisterCallback(softTouchFrameCallback, on: dev)
            bridge.stopDevice(dev)
        }
        if let dev = dedicatedActuatorDevice, let act = dedicatedActuator {
            bridge.releaseDefaultActuator(device: dev, actuator: act)
        }

        retainedDevices.removeAll()
        deviceRefs.removeAll()
        dedicatedActuatorDevice = nil
        dedicatedActuator = nil
        isConnected = false
    }

    /// Always called on quit / disable / standard preset so macOS trackpad never gets stuck silent.
    func restoreSystemDefaults() {
        if let actuator = dedicatedActuator {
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
        if !visible {
            config.isScaleMode = false
        }
        stateLock.unlock()

        if visible {
            refreshAccessibilityPermission()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.activeContacts = []
                self?.currentPressure = 0
                self?.rawGrams = 0
                self?.hasScaleContact = false
            }
        }
    }

    func setScaleMode(_ enabled: Bool) {
        stateLock.lock()
        config.isScaleMode = enabled
        stateLock.unlock()

        if !enabled {
            DispatchQueue.main.async { [weak self] in
                self?.rawGrams = 0
                self?.hasScaleContact = false
            }
        }
    }

    func refreshAccessibilityPermission() {
        let trusted = AXIsProcessTrusted()
        let update = { [weak self] in
            guard let self else { return }
            let changed = (self.hasAccessibilityPermission != trusted)
            self.hasAccessibilityPermission = trusted
            if trusted {
                self.stopPermissionPolling()
                if changed || self.eventTap == nil {
                    self.installLowLatencyClickTap()
                    self.applySystemSuppressionState()
                }
            }
        }
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }

    private func startPermissionPollingIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.permissionPollTimer == nil else { return }
            self.permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                self?.refreshAccessibilityPermission()
            }
        }
    }

    private func stopPermissionPolling() {
        DispatchQueue.main.async { [weak self] in
            self?.permissionPollTimer?.invalidate()
            self?.permissionPollTimer = nil
        }
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        startPermissionPollingIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshAccessibilityPermission()
        }
    }

    /// Lets the user audition the current haptic feel by clicking on the 1:1 visual trackpad.
    func triggerPreviewPulse(at normalizedPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        let silent = settings.silentClick
        let strength = settings.hapticStrength
        if !silent && strength > 0.005 {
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
        let trusted = AXIsProcessTrusted()
        // Never silence Apple's trackpad before Accessibility is granted (unless user explicitly chose Silent mode).
        // Otherwise new users would experience a dead/silent trackpad before completing authorization.
        let suppressSystemHaptic = settings.isEnabled && (settings.silentClick || trusted)

        if let actuator = dedicatedActuator {
            bridge.setSystemActuationsEnabled(!suppressSystemHaptic, on: actuator)
        }
        // Only suppress system force response when Light Click interception is enabled AND Accessibility is granted
        let suppressForceResponse = settings.isEnabled && settings.lightClickEnabled && trusted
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
        if cfg.isPopoverVisible {
            contacts.reserveCapacity(n)
        }

        var peakPressure: Double = 0
        var totalGrams: Double = 0
        var activeTouchCount = 0
        var avgX: Double = 0
        var avgY: Double = 0

        if let touchesPtr, n > 0 {
            for i in 0..<n {
                let t = touchesPtr[i]
                guard t.state >= 3 && t.state <= 5 else { continue }

                // Real Force Touch sensor reading in grams (same sensor used by TrackWeight)
                let realPressure = Double(max(0, t.pressure))
                let visualPressure = realPressure > 0 ? realPressure : Double(max(0, t.total * 18.0))
                let x = min(1.0, max(0.0, Double(t.normalized.position.x)))
                let y = min(1.0, max(0.0, 1.0 - Double(t.normalized.position.y)))

                activeTouchCount += 1
                avgX += x
                avgY += y
                if realPressure > totalGrams {
                    totalGrams = realPressure
                }
                if visualPressure > peakPressure {
                    peakPressure = visualPressure
                }

                if cfg.isPopoverVisible {
                    contacts.append(TouchContact(
                        id: t.identifier,
                        x: x,
                        y: y,
                        pressure: min(1.0, visualPressure / 180.0),
                        size: Double(max(6.0, min(28.0, t.majorAxis * 1.6)))
                    ))
                }
            }
        }

        if activeTouchCount > 0 {
            avgX /= Double(activeTouchCount)
            avgY /= Double(activeTouchCount)
            lastContactX = avgX
            lastContactY = avgY
        }

        // Custom light-click state machine (paused while in Scale mode so weighing objects never triggers clicks)
        if !cfg.isScaleMode && cfg.isEnabled && cfg.lightClickEnabled && activeTouchCount >= 1 && activeTouchCount <= 2 && AXIsProcessTrusted() {
            let engageThreshold = cfg.pressureThreshold
            let releaseThreshold = cfg.pressureThreshold * 0.68

            if !clickActive && peakPressure >= engageThreshold {
                clickActive = true
                clickIsRightButton = (activeTouchCount == 2)
                // Fire ONE crisp pulse on press-down (never a second pulse on release!)
                if !cfg.silentClick && cfg.hapticStrength > 0.005 {
                    fireHaptic(strength: cfg.hapticStrength)
                }
                synthesizeMouseEvent(down: true, rightButton: clickIsRightButton)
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
                let snapshotGrams = totalGrams
                let snapshotHasContact = activeTouchCount > 0
                let snapshotEngaged = clickActive
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.activeContacts = snapshotContacts
                    self.currentPressure = snapshotPressure
                    self.rawGrams = snapshotGrams
                    self.hasScaleContact = snapshotHasContact
                    self.isClickEngaged = snapshotEngaged
                }
            }
        }
    }

    // MARK: - Zero-Latency Native Click Haptic Handler

    fileprivate func handleNativeMouseDown() {
        stateLock.lock()
        let cfg = config
        stateLock.unlock()

        // Only fire for native system clicks when Soft Touch is active and Light Click interception is OFF
        guard cfg.isEnabled && !cfg.lightClickEnabled else { return }

        if !cfg.silentClick && cfg.hapticStrength > 0.005 {
            fireHaptic(strength: cfg.hapticStrength)
        }
        if cfg.isPopoverVisible {
            emitRipple(
                x: lastContactX,
                y: lastContactY,
                strength: cfg.silentClick ? 0.25 : max(0.25, cfg.hapticStrength),
                isSilent: cfg.silentClick
            )
        }
    }

    private func installLowLatencyClickTap() {
        removeLowLatencyClickTap()

        let mask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
        if let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: softTouchEventTapCallback,
            userInfo: nil
        ) {
            self.eventTap = tap
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                guard let self, let source else { return }
                let rl = CFRunLoopGetCurrent()
                self.eventTapRunLoop = rl
                CFRunLoopAddSource(rl, source, .commonModes)
                CGEvent.tapEnable(tap: tap, enable: true)
                CFRunLoopRun()
            }
            return
        }

        // Fallback if listenOnly tap is unavailable (e.g. before Input Monitoring / Accessibility)
        fallbackGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.handleNativeMouseDown()
        }
        fallbackLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            self?.handleNativeMouseDown()
            return event
        }
    }

    private func removeLowLatencyClickTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        if let rl = eventTapRunLoop {
            CFRunLoopStop(rl)
            eventTapRunLoop = nil
        }
        if let monitor = fallbackGlobalMonitor {
            NSEvent.removeMonitor(monitor)
            fallbackGlobalMonitor = nil
        }
        if let monitor = fallbackLocalMonitor {
            NSEvent.removeMonitor(monitor)
            fallbackLocalMonitor = nil
        }
    }

    // MARK: - Direct Hardware Haptic Actuation (Zero-Latency, Single Pulse)

    fileprivate func reenableEventTapIfNeeded() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    private func fireHaptic(strength: Double) {
        let amplitude = Float(min(1.0, max(0.01, strength)))
        if let actuator = dedicatedActuator {
            _ = bridge.actuate(actuator, actuationID: 1, amplitude: amplitude)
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

private let softTouchEventTapCallback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        SoftTouchEngine.activeInstance?.reenableEventTapIfNeeded()
        return Unmanaged.passUnretained(event)
    }
    if type == .leftMouseDown || type == .rightMouseDown {
        SoftTouchEngine.activeInstance?.handleNativeMouseDown()
    }
    return Unmanaged.passUnretained(event)
}

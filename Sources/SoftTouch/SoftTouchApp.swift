import AppKit
import Combine
import SwiftUI

@main
final class SoftTouchAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var settings: TrackpadSettings!
    private var engine: SoftTouchEngine!
    private var cancellables = Set<AnyCancellable>()
    private var globalClickMonitor: Any?

    static func main() {
        let app = NSApplication.shared
        let delegate = SoftTouchAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure clean hardware restoration on termination signals
        signal(SIGTERM) { _ in
            SoftTouchEngine.activeInstance?.restoreSystemDefaults()
            exit(0)
        }
        signal(SIGINT) { _ in
            SoftTouchEngine.activeInstance?.restoreSystemDefaults()
            exit(0)
        }

        settings = TrackpadSettings()
        settings.launchAtLogin = LaunchAtLoginManager.shared.isEnabled

        engine = SoftTouchEngine(settings: settings)
        engine.start()

        setupPopover()
        setupStatusItem()
        observeIconState()

        // Guide first-time users immediately if Accessibility permission hasn't been granted yet
        if !engine.hasAccessibilityPermission && settings.isEnabled && !settings.silentClick {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, let button = self.statusItem?.button, !self.popover.isShown else { return }
                self.togglePopover(button)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine?.stop()
    }

    // MARK: - Status Bar & Popover

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }

        updateStatusBarIcon()
        button.action = #selector(handleStatusBarClick(_:))
        button.target = self
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let contentView = PopoverView(
            settings: settings,
            engine: engine,
            onToggleLaunchAtLogin: { [weak self] enabled in
                let actual = LaunchAtLoginManager.shared.setEnabled(enabled)
                if actual != enabled {
                    DispatchQueue.main.async {
                        self?.settings.launchAtLogin = actual
                    }
                }
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        let hostingController = NSHostingController(rootView: contentView)
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController
    }

    private func observeIconState() {
        Publishers.CombineLatest(settings.$isEnabled, settings.$silentClick)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in
                self?.updateStatusBarIcon()
            }
            .store(in: &cancellables)
    }

    private func updateStatusBarIcon() {
        guard let button = statusItem?.button else { return }
        let symbolName: String
        if !settings.isEnabled {
            symbolName = "hand.tap"
        } else if settings.silentClick {
            symbolName = "speaker.slash.fill"
        } else {
            symbolName = "hand.tap.fill"
        }

        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Soft Touch")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.alphaValue = settings.isEnabled ? 1.0 : 0.55
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }

        if event.type == .rightMouseUp {
            showContextMenu(from: sender)
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            closePopover()
        } else {
            engine.setPopoverVisible(true)
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            startGlobalDismissMonitor()
        }
    }

    private func closePopover() {
        popover.performClose(nil)
        engine.setPopoverVisible(false)
        stopGlobalDismissMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        engine.setPopoverVisible(false)
        stopGlobalDismissMonitor()
    }

    private func startGlobalDismissMonitor() {
        stopGlobalDismissMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.popover.isShown else { return }
            self.closePopover()
        }
    }

    private func stopGlobalDismissMonitor() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }

    // MARK: - Right-Click Quick Menu

    private func showContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let titleItem = NSMenuItem(title: "Soft Touch", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        menu.addItem(.separator())

        for preset in TrackpadPreset.allCases {
            let item = NSMenuItem(title: "\(preset.title) (\(preset.subtitle))", action: #selector(selectPresetFromMenu(_:)), keyEquivalent: "")
            item.representedObject = preset.rawValue
            item.state = (settings.activePreset == preset) ? .on : .off
            item.target = self
            menu.addItem(item)
        }

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出 Soft Touch", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func selectPresetFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let preset = TrackpadPreset(rawValue: raw) else { return }
        settings.apply(preset: preset)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

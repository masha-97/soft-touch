import Foundation
import ServiceManagement

/// Manages native macOS Launch at Login registration via `SMAppService.mainApp`.
final class LaunchAtLoginManager {
    static let shared = LaunchAtLoginManager()

    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return isEnabled
        } catch {
            NSLog("[SoftTouch] LaunchAtLogin update failed: \(error.localizedDescription)")
            return isEnabled
        }
    }
}

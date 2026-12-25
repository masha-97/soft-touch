import Foundation
import Combine

/// Quick-switch presets for trackpad feel.
enum TrackpadPreset: String, CaseIterable, Identifiable {
    case feather
    case soft
    case silent
    case standard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feather:  return "极轻"
        case .soft:     return "轻柔"
        case .silent:   return "静音"
        case .standard: return "标准"
        }
    }

    var subtitle: String {
        switch self {
        case .feather:  return "Feather"
        case .soft:     return "Soft"
        case .silent:   return "Silent"
        case .standard: return "Standard"
        }
    }

    var iconName: String {
        switch self {
        case .feather:  return "wind"
        case .soft:     return "hand.tap"
        case .silent:   return "speaker.slash"
        case .standard: return "macbook"
        }
    }

    var defaultThreshold: Double {
        switch self {
        case .feather:  return 75
        case .soft:     return 125
        case .silent:   return 125
        case .standard: return 150
        }
    }

    var defaultHapticStrength: Double {
        switch self {
        case .feather:  return 0.06
        case .soft:     return 0.082
        case .silent:   return 0.0
        case .standard: return 0.75
        }
    }

    var defaultSilentClick: Bool {
        self == .silent
    }

    var defaultLightClickEnabled: Bool {
        self == .feather
    }
}

/// Persistent user settings for Soft Touch.
final class TrackpadSettings: ObservableObject {
    private enum Keys {
        static let isEnabled = "softTouch.isEnabled"
        static let lightClickEnabled = "softTouch.lightClickEnabled"
        static let silentClick = "softTouch.silentClick"
        static let pressureThreshold = "softTouch.pressureThreshold"
        static let hapticStrength = "softTouch.hapticStrength"
        static let activePreset = "softTouch.activePreset"
        static let launchAtLogin = "softTouch.launchAtLogin"
    }

    private let defaults = UserDefaults.standard
    private var isApplyingPreset = false

    @Published var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Keys.isEnabled) }
    }

    /// When enabled, Soft Touch intercepts light-pressure clicks below Apple's heavy threshold.
    @Published var lightClickEnabled: Bool {
        didSet {
            defaults.set(lightClickEnabled, forKey: Keys.lightClickEnabled)
            if !isApplyingPreset { syncPresetMatch() }
        }
    }

    /// Suppresses physical Taptic Engine vibration completely.
    @Published var silentClick: Bool {
        didSet {
            defaults.set(silentClick, forKey: Keys.silentClick)
            if !isApplyingPreset { syncPresetMatch() }
        }
    }

    /// Trigger pressure threshold (35 = ultra-light, 180 = firm).
    @Published var pressureThreshold: Double {
        didSet {
            defaults.set(pressureThreshold, forKey: Keys.pressureThreshold)
            if !isApplyingPreset { syncPresetMatch() }
        }
    }

    /// Custom haptic actuation intensity [0.0 ... 1.0].
    @Published var hapticStrength: Double {
        didSet {
            defaults.set(hapticStrength, forKey: Keys.hapticStrength)
            if !isApplyingPreset { syncPresetMatch() }
        }
    }

    /// Currently highlighted preset (nil if user customized sliders manually).
    @Published var activePreset: TrackpadPreset? {
        didSet { defaults.set(activePreset?.rawValue, forKey: Keys.activePreset) }
    }

    @Published var launchAtLogin: Bool {
        didSet { defaults.set(launchAtLogin, forKey: Keys.launchAtLogin) }
    }

    init() {
        let hasInitialized = defaults.object(forKey: Keys.pressureThreshold) != nil
        self.isEnabled = hasInitialized ? defaults.bool(forKey: Keys.isEnabled) : true
        self.lightClickEnabled = hasInitialized ? defaults.bool(forKey: Keys.lightClickEnabled) : TrackpadPreset.soft.defaultLightClickEnabled
        self.silentClick = hasInitialized ? defaults.bool(forKey: Keys.silentClick) : false
        self.pressureThreshold = hasInitialized ? defaults.double(forKey: Keys.pressureThreshold) : TrackpadPreset.soft.defaultThreshold
        self.hapticStrength = hasInitialized ? defaults.double(forKey: Keys.hapticStrength) : TrackpadPreset.soft.defaultHapticStrength
        self.launchAtLogin = defaults.bool(forKey: Keys.launchAtLogin)

        if let raw = defaults.string(forKey: Keys.activePreset),
           let preset = TrackpadPreset(rawValue: raw) {
            self.activePreset = preset
        } else {
            self.activePreset = hasInitialized ? nil : .soft
        }
    }

    func apply(preset: TrackpadPreset) {
        isApplyingPreset = true
        defer { isApplyingPreset = false }

        if preset == .standard {
            isEnabled = false
            lightClickEnabled = false
            silentClick = false
            pressureThreshold = preset.defaultThreshold
            hapticStrength = preset.defaultHapticStrength
        } else {
            isEnabled = true
            lightClickEnabled = preset.defaultLightClickEnabled
            silentClick = preset.defaultSilentClick
            pressureThreshold = preset.defaultThreshold
            hapticStrength = preset.defaultHapticStrength
        }
        activePreset = preset
    }

    private func syncPresetMatch() {
        if !isEnabled {
            activePreset = .standard
            return
        }
        for preset in TrackpadPreset.allCases where preset != .standard {
            let thresholdClose = abs(pressureThreshold - preset.defaultThreshold) < 4
            let hapticClose = abs(hapticStrength - preset.defaultHapticStrength) < 0.04
            if thresholdClose && hapticClose && silentClick == preset.defaultSilentClick && lightClickEnabled == preset.defaultLightClickEnabled {
                activePreset = preset
                return
            }
        }
        activePreset = nil
    }
}

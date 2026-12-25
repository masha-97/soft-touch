import Foundation

/// A single finger contact point reported by the Force Touch trackpad.
struct TouchContact: Identifiable, Equatable {
    let id: Int32
    /// Normalized X position in [0, 1] (left to right)
    let x: Double
    /// Normalized Y position in [0, 1] (bottom to top in MultitouchSupport; converted to top-down for SwiftUI)
    let y: Double
    /// Normalized contact intensity / pressure proxy
    let pressure: Double
    /// Contact ellipse size (major axis)
    let size: Double
}

/// Visual haptic ripple rendered on the 1:1 hardware trackpad surface when a click triggers.
struct HapticRipple: Identifiable, Equatable {
    let id = UUID()
    /// Normalized X in [0, 1]
    let x: Double
    /// Normalized Y in [0, 1] (top-down)
    let y: Double
    /// Strength in [0, 1]
    let strength: Double
    /// Whether the ripple was a silent click (soft cyan ring) or tactile click (luminous ring)
    let isSilent: Bool
    let createdAt: Date = Date()
}

/// Physical metadata read directly from the connected Force Touch trackpad.
struct TrackpadHardwareInfo: Equatable {
    let deviceID: UInt64
    let isBuiltIn: Bool
    let supportsForce: Bool
    let supportsActuation: Bool
    let widthMM: Double
    let heightMM: Double

    var aspectRatio: Double {
        guard heightMM > 0 else { return 1.62 }
        return max(1.2, min(2.0, widthMM / heightMM))
    }

    var dimensionLabel: String {
        if widthMM > 0 && heightMM > 0 {
            return String(format: "%.0f × %.0f mm", widthMM, heightMM)
        }
        return "Force Touch"
    }

    static let fallback = TrackpadHardwareInfo(
        deviceID: 0,
        isBuiltIn: true,
        supportsForce: true,
        supportsActuation: true,
        widthMM: 122,
        heightMM: 74
    )
}

import SwiftUI

/// A 1:1 hardware-faithful, interactive Force Touch Trackpad visualization.
/// Mirrors the real trackpad's physical aspect ratio, renders live finger positions,
/// pressure glow, and concentric haptic ripple waves in real time.
struct TrackpadHardwareView: View {
    @ObservedObject var engine: SoftTouchEngine
    @ObservedObject var settings: TrackpadSettings

    private let maxPressureScale: Double = 180.0

    var body: some View {
        VStack(spacing: 10) {
            // 1:1 Physical Trackpad Deck
            GeometryReader { geo in
                let deckWidth = geo.size.width
                let deckHeight = geo.size.height

                ZStack {
                    // 1. Machined aluminum palmrest recess shadow
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .padding(-1.5)

                    // 2. Anodized aluminum chamfered bezel
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(white: 0.78),
                                    Color(white: 0.56),
                                    Color(white: 0.44),
                                    Color(white: 0.62)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 6)

                    // 3. Frosted glass Force Touch surface
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.16, green: 0.18, blue: 0.22),
                                    Color(red: 0.12, green: 0.14, blue: 0.18),
                                    Color(red: 0.10, green: 0.11, blue: 0.15)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .padding(2.5)

                    // 4. Subtle top specular reflection across the glass deck
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color.white.opacity(0.08),
                                    Color.clear
                                ],
                                center: .top,
                                startRadius: 4,
                                endRadius: deckWidth * 0.65
                            )
                        )
                        .padding(2.5)

                    // 5. Hairline inner glass highlight (lights up cyan when click engages)
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(
                            engine.isClickEngaged
                                ? Color.cyan.opacity(0.65)
                                : Color.white.opacity(0.14),
                            lineWidth: engine.isClickEngaged ? 1.4 : 0.8
                        )
                        .padding(2.5)
                        .animation(.easeOut(duration: 0.12), value: engine.isClickEngaged)

                    // 6. Subtle center crosshair micro-reticle
                    TrackpadReticle()
                        .stroke(Color.white.opacity(0.045), lineWidth: 0.6)
                        .padding(16)

                    // 7. Concentric haptic ripples
                    ForEach(engine.ripples) { ripple in
                        HapticRippleEffect(ripple: ripple)
                            .position(
                                x: max(12, min(deckWidth - 12, ripple.x * deckWidth)),
                                y: max(12, min(deckHeight - 12, ripple.y * deckHeight))
                            )
                    }

                    // 8. Live multi-touch finger spots
                    ForEach(engine.activeContacts) { contact in
                        FingerContactSpot(
                            contact: contact,
                            isEngaged: engine.isClickEngaged,
                            isSilent: settings.silentClick
                        )
                        .position(
                            x: max(10, min(deckWidth - 10, contact.x * deckWidth)),
                            y: max(10, min(deckHeight - 10, contact.y * deckHeight))
                        )
                    }

                    // 9. Idle micro-labels (hardware dimensions + audition hint)
                    VStack {
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(engine.isConnected ? Color.green.opacity(0.85) : Color.orange)
                                    .frame(width: 5, height: 5)
                                Text(engine.hardwareInfo.dimensionLabel)
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.38))
                            }
                            Spacer()
                            Text(settings.isEnabled ? (settings.silentClick ? "SILENT" : "CUSTOM") : "BYPASS")
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                .tracking(0.8)
                                .foregroundStyle(
                                    settings.isEnabled
                                        ? (settings.silentClick ? Color.cyan.opacity(0.75) : Color.white.opacity(0.5))
                                        : Color.white.opacity(0.28)
                                )
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 9)

                        Spacer()

                        if engine.activeContacts.isEmpty && engine.ripples.isEmpty {
                            Text("点击触控板预览手感 · 实时镜像")
                                .font(.system(size: 9.5, weight: .regular))
                                .foregroundStyle(.white.opacity(0.26))
                                .padding(.bottom, 9)
                        }
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { value in
                            let nx = max(0.08, min(0.92, value.location.x / max(1, deckWidth)))
                            let ny = max(0.08, min(0.92, value.location.y / max(1, deckHeight)))
                            engine.triggerPreviewPulse(at: CGPoint(x: nx, y: ny))
                        }
                )
            }
            .aspectRatio(engine.hardwareInfo.aspectRatio, contentMode: .fit)

            // Live Force Pressure Bar with Threshold Marker
            ForceGaugeBar(
                currentPressure: engine.currentPressure,
                threshold: settings.pressureThreshold,
                maxScale: maxPressureScale,
                isEnabled: settings.isEnabled && settings.lightClickEnabled,
                isEngaged: engine.isClickEngaged
            )
        }
    }
}

private struct TrackpadReticle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let cx = rect.midX
        let cy = rect.midY
        path.move(to: CGPoint(x: cx - 10, y: cy))
        path.addLine(to: CGPoint(x: cx + 10, y: cy))
        path.move(to: CGPoint(x: cx, y: cy - 10))
        path.addLine(to: CGPoint(x: cx, y: cy + 10))
        return path
    }
}

private struct FingerContactSpot: View {
    let contact: TouchContact
    let isEngaged: Bool
    let isSilent: Bool

    var body: some View {
        let baseSize = max(14.0, contact.size)
        let glowSize = baseSize + contact.pressure * 28.0
        let accent: Color = isEngaged
            ? Color(red: 0.45, green: 0.92, blue: 1.0)
            : (isSilent ? Color(red: 0.55, green: 0.85, blue: 0.95) : Color(red: 0.68, green: 0.90, blue: 1.0))

        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            accent.opacity(0.55 + contact.pressure * 0.35),
                            accent.opacity(0.12),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: glowSize * 0.55
                    )
                )
                .frame(width: glowSize, height: glowSize)

            Circle()
                .fill(Color.white.opacity(0.88))
                .frame(width: 8 + contact.pressure * 5, height: 8 + contact.pressure * 5)
                .shadow(color: accent.opacity(0.8), radius: 6)
        }
        .allowsHitTesting(false)
    }
}

private struct HapticRippleEffect: View {
    let ripple: HapticRipple
    @State private var expanded = false

    var body: some View {
        let maxDiameter = 68.0 + ripple.strength * 62.0
        let ringColor = ripple.isSilent
            ? Color(red: 0.48, green: 0.88, blue: 1.0)
            : Color(red: 0.65, green: 0.95, blue: 1.0)

        ZStack {
            ForEach(0..<3, id: \.self) { idx in
                let scale = 1.0 - Double(idx) * 0.24
                Circle()
                    .strokeBorder(
                        ringColor.opacity(expanded ? 0.0 : (0.72 - Double(idx) * 0.16)),
                        lineWidth: idx == 0 ? 1.8 : 1.1
                    )
                    .frame(
                        width: expanded ? maxDiameter * scale : 12,
                        height: expanded ? maxDiameter * scale : 12
                    )
                    .animation(
                        .easeOut(duration: 0.56).delay(Double(idx) * 0.055),
                        value: expanded
                    )
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            expanded = true
        }
    }
}

private struct ForceGaugeBar: View {
    let currentPressure: Double
    let threshold: Double
    let maxScale: Double
    let isEnabled: Bool
    let isEngaged: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("实时压力")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%.0f / %.0f", currentPressure, threshold))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(isEngaged ? Color.cyan : .secondary)
            }

            GeometryReader { geo in
                let w = geo.size.width
                let progress = min(1.0, max(0.0, currentPressure / maxScale))
                let thresholdX = min(1.0, max(0.0, threshold / maxScale)) * w

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.09))
                        .frame(height: 5)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isEngaged
                                    ? [Color.cyan, Color(red: 0.45, green: 0.95, blue: 1.0)]
                                    : [Color.accentColor.opacity(0.65), Color.cyan.opacity(0.85)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, w * progress), height: 5)
                        .animation(.linear(duration: 0.04), value: progress)

                    if isEnabled {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.white.opacity(0.9))
                            .frame(width: 2, height: 9)
                            .shadow(color: .cyan.opacity(0.7), radius: 3)
                            .offset(x: max(0, min(w - 2, thresholdX - 1)))
                    }
                }
                .frame(height: 9)
            }
            .frame(height: 9)
        }
    }
}

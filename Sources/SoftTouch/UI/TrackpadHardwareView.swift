import SwiftUI

/// A 1:1 hardware-faithful, interactive Force Touch Trackpad visualization.
/// Stays completely persistent when switching between Force Touch mode and Digital Scale mode,
/// smoothly morphing its glass overlay without layout jumps or flicker.
struct TrackpadHardwareView: View {
    @ObservedObject var engine: SoftTouchEngine
    @ObservedObject var settings: TrackpadSettings

    var isScaleMode: Bool = false
    var netGrams: Double = 0
    var tareOffset: Double = 0
    var peakGrams: Double = 0
    var unit: ScaleUnit = .grams

    private let maxPressureScale: Double = 180.0
    private let maxGaugeGrams: Double = 500.0
    private let deckWidth: CGFloat = 336

    var body: some View {
        let deckHeight = round(deckWidth / CGFloat(engine.hardwareInfo.aspectRatio))
        let isHighlighted = isScaleMode ? engine.hasScaleContact : engine.isClickEngaged

        VStack(spacing: 10) {
            // Persistent 1:1 Physical Trackpad Deck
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
                                Color(red: 0.15, green: 0.17, blue: 0.21),
                                Color(red: 0.11, green: 0.13, blue: 0.17),
                                Color(red: 0.09, green: 0.10, blue: 0.14)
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

                // 5. Hairline inner glass highlight
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(
                        isHighlighted ? Color.cyan.opacity(0.62) : Color.white.opacity(0.14),
                        lineWidth: isHighlighted ? 1.4 : 0.8
                    )
                    .padding(2.5)
                    .animation(.easeOut(duration: 0.16), value: isHighlighted)

                // 6. Live multi-touch finger spots (shared seamlessly in both modes)
                ForEach(engine.activeContacts) { contact in
                    FingerContactSpot(
                        contact: contact,
                        isEngaged: isHighlighted,
                        isSilent: settings.silentClick,
                        subtle: isScaleMode
                    )
                    .position(
                        x: max(10, min(deckWidth - 10, contact.x * deckWidth)),
                        y: max(10, min(deckHeight - 10, contact.y * deckHeight))
                    )
                }

                // 7. Mode-specific glass HUD overlay (smooth crossfade + subtle scale)
                if isScaleMode {
                    scaleGlassOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    trackpadGlassOverlay(deckWidth: deckWidth, deckHeight: deckHeight)
                        .transition(.opacity.combined(with: .scale(scale: 1.03)))
                }
            }
            .frame(width: deckWidth, height: deckHeight)
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        guard !isScaleMode else { return }
                        let nx = max(0.08, min(0.92, value.location.x / max(1, deckWidth)))
                        let ny = max(0.08, min(0.92, value.location.y / max(1, deckHeight)))
                        engine.triggerPreviewPulse(at: CGPoint(x: nx, y: ny))
                    }
            )

            // Persistent Bottom Gauge Bar (smoothly morphs between Force Pressure and Weight Capacity)
            if isScaleMode {
                ScaleGaugeBar(
                    netGrams: netGrams,
                    peakGrams: peakGrams,
                    maxGrams: maxGaugeGrams,
                    hasContact: engine.hasScaleContact
                )
                .transition(.opacity)
            } else {
                ForceGaugeBar(
                    currentPressure: engine.currentPressure,
                    threshold: settings.pressureThreshold,
                    maxScale: maxPressureScale,
                    isEnabled: settings.isEnabled,
                    isEngaged: engine.isClickEngaged
                )
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.84), value: isScaleMode)
    }

    // MARK: - Trackpad Mode Glass HUD

    @ViewBuilder
    private func trackpadGlassOverlay(deckWidth: CGFloat, deckHeight: CGFloat) -> some View {
        ZStack {
            TrackpadReticle()
                .stroke(Color.white.opacity(0.045), lineWidth: 0.6)
                .padding(16)

            ForEach(engine.ripples) { ripple in
                HapticRippleEffect(ripple: ripple)
                    .position(
                        x: max(12, min(deckWidth - 12, ripple.x * deckWidth)),
                        y: max(12, min(deckHeight - 12, ripple.y * deckHeight))
                    )
            }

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
        }
        .allowsHitTesting(false)
    }

    // MARK: - Scale Mode Glass HUD

    private var scaleGlassOverlay: some View {
        VStack {
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(engine.hasScaleContact ? Color.cyan : Color.white.opacity(0.28))
                        .frame(width: 6, height: 6)
                    Text(engine.hasScaleContact ? "称重中" : "等待触控接触")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                if tareOffset > 0.1 {
                    Text(String(format: "去皮 -%.1fg", tareOffset))
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.cyan.opacity(0.88))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.cyan.opacity(0.16)))
                } else {
                    Text("FORCE SCALE")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.38))
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 9)

            Spacer()

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(unit.format(netGrams))
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(engine.hasScaleContact ? Color.white : Color.white.opacity(0.42))
                    .contentTransition(.numericText())
                Text(unit.rawValue)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.cyan.opacity(0.85))
            }

            Spacer()

            Text("建议称重 ≤ 500 g · 触控边缘即可触发电容")
                .font(.system(size: 9, weight: .regular))
                .foregroundStyle(.white.opacity(0.28))
                .padding(.bottom, 9)
        }
        .allowsHitTesting(false)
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
    let subtle: Bool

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
                            accent.opacity((subtle ? 0.28 : 0.55) + contact.pressure * (subtle ? 0.15 : 0.35)),
                            accent.opacity(0.08),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: glowSize * 0.55
                    )
                )
                .frame(width: glowSize, height: glowSize)

            if !subtle {
                Circle()
                    .fill(Color.white.opacity(0.88))
                    .frame(width: 8 + contact.pressure * 5, height: 8 + contact.pressure * 5)
                    .shadow(color: accent.opacity(0.8), radius: 6)
            }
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

private struct ScaleGaugeBar: View {
    let netGrams: Double
    let peakGrams: Double
    let maxGrams: Double
    let hasContact: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("实时量程")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "峰值 %.1f g", peakGrams))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(hasContact ? Color.cyan : .secondary)
            }

            GeometryReader { geo in
                let w = geo.size.width
                let progress = min(1.0, max(0.0, netGrams / maxGrams))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.09))
                        .frame(height: 5)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.cyan, Color(red: 0.45, green: 0.96, blue: 1.0)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, w * progress), height: 5)
                        .animation(.linear(duration: 0.05), value: progress)
                }
                .frame(height: 9)
            }
            .frame(height: 9)
        }
    }
}

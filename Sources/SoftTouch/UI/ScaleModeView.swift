import SwiftUI

enum ScaleUnit: String, CaseIterable {
    case grams = "g"
    case ounces = "oz"

    func format(_ grams: Double) -> String {
        switch self {
        case .grams:
            return String(format: "%.1f", grams)
        case .ounces:
            return String(format: "%.2f", grams / 28.349523125)
        }
    }
}

/// Turns the 1:1 Force Touch Trackpad surface into a precision digital gram scale.
struct ScaleModeView: View {
    @ObservedObject var engine: SoftTouchEngine

    @State private var tareOffset: Double = 0
    @State private var peakGrams: Double = 0
    @State private var unit: ScaleUnit = .grams
    @State private var smoothedGrams: Double = 0

    private let deckWidth: CGFloat = 336
    private let maxGaugeGrams: Double = 500.0

    private var netGrams: Double {
        max(0.0, smoothedGrams - tareOffset)
    }

    var body: some View {
        let deckHeight = round(deckWidth / CGFloat(engine.hardwareInfo.aspectRatio))

        VStack(spacing: 12) {
            // 1:1 Hardware Scale Deck
            ZStack {
                // Recessed aluminum bezel
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.45))
                    .padding(-1.5)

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

                // Dark precision glass deck
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.12, green: 0.15, blue: 0.19),
                                Color(red: 0.09, green: 0.11, blue: 0.15)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .padding(2.5)

                // Active edge glow when weighing
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(
                        engine.hasScaleContact ? Color.cyan.opacity(0.55) : Color.white.opacity(0.12),
                        lineWidth: engine.hasScaleContact ? 1.3 : 0.8
                    )
                    .padding(2.5)

                // Subtle live contact glow underneath the digits
                ForEach(engine.activeContacts) { contact in
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.cyan.opacity(0.32), Color.clear],
                                center: .center,
                                startRadius: 2,
                                endRadius: 34
                            )
                        )
                        .frame(width: 68, height: 68)
                        .position(
                            x: max(12, min(deckWidth - 12, contact.x * deckWidth)),
                            y: max(12, min(deckHeight - 12, contact.y * deckHeight))
                        )
                }

                // Top status strip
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
                                .foregroundStyle(Color.cyan.opacity(0.85))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.cyan.opacity(0.15)))
                        } else {
                            Text("FORCE SCALE")
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                .tracking(0.8)
                                .foregroundStyle(.white.opacity(0.35))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)

                    Spacer()

                    // Huge precision digital weight readout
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

                    // Bottom capacity bar + peak readout
                    VStack(spacing: 4) {
                        GeometryReader { geo in
                            let frac = min(1.0, max(0.0, netGrams / maxGaugeGrams))
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.10))
                                    .frame(height: 4)
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.cyan, Color(red: 0.45, green: 0.96, blue: 1.0)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: geo.size.width * frac, height: 4)
                            }
                        }
                        .frame(height: 4)

                        HStack {
                            Text(String(format: "峰值 %.1f g", peakGrams))
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.42))
                            Spacer()
                            Text("建议 ≤ 500 g")
                                .font(.system(size: 9, weight: .regular))
                                .foregroundStyle(.white.opacity(0.30))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }
            }
            .frame(width: deckWidth, height: deckHeight)

            // Scale Control Buttons
            HStack(spacing: 8) {
                Button {
                    tare()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "scalemass.fill")
                        Text("去皮归零")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .disabled(!engine.hasScaleContact)

                Button {
                    tareOffset = 0
                    peakGrams = 0
                } label: {
                    Text("重置")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.bordered)

                Button {
                    unit = (unit == .grams) ? .ounces : .grams
                } label: {
                    Text(unit == .grams ? "g / oz" : "oz / g")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.bordered)
            }

            // Practical kitchen/object weighing tip
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.yellow.opacity(0.85))
                    .padding(.top, 1)

                Text("MacBook 触控板需电容触发：称非导电物品时，可先用一根手指轻触触控板边缘（或垫一张微湿纸巾/金属勺），点「去皮归零」后再放上物品即可读出克数。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
            )
        }
        .onChange(of: engine.rawGrams) { _, newValue in
            if !engine.hasScaleContact || newValue <= 0.01 {
                smoothedGrams = 0
                tareOffset = 0
            } else {
                // Smooth EMA filter for steady digital scale readout
                smoothedGrams = smoothedGrams == 0 ? newValue : (smoothedGrams * 0.72 + newValue * 0.28)
                let currentNet = max(0.0, smoothedGrams - tareOffset)
                if currentNet > peakGrams {
                    peakGrams = currentNet
                }
            }
        }
    }

    private func tare() {
        guard engine.hasScaleContact else { return }
        tareOffset = smoothedGrams
        peakGrams = 0
    }
}

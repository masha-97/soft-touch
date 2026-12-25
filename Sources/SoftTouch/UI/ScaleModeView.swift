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

/// Compact bottom controls for Digital Scale mode (pairs seamlessly beneath the persistent 1:1 trackpad deck).
struct ScaleControlsView: View {
    let hasContact: Bool
    @Binding var unit: ScaleUnit
    let onTare: () -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 11) {
            HStack(spacing: 8) {
                Button(action: onTare) {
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
                .disabled(!hasContact)

                Button(action: onReset) {
                    Text("重置")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.bordered)

                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        unit = (unit == .grams) ? .ounces : .grams
                    }
                } label: {
                    Text(unit == .grams ? "g / oz" : "oz / g")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.bordered)
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.yellow.opacity(0.85))
                    .padding(.top, 1)

                Text("MacBook 触控板需电容触发：称非导电物品时，可先用一根手指轻触触控板边缘（或垫微湿纸巾/金属勺），点「去皮归零」后再放上物品即可读出克数。")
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
    }
}

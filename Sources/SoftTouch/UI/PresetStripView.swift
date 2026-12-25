import SwiftUI

/// 4 tactile preset pills for one-click trackpad feel switching.
struct PresetStripView: View {
    @ObservedObject var settings: TrackpadSettings
    let onPresetSelected: (TrackpadPreset) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(TrackpadPreset.allCases) { preset in
                let isSelected = settings.activePreset == preset
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                        settings.apply(preset: preset)
                    }
                    onPresetSelected(preset)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: preset.iconName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isSelected ? Color.cyan : Color.primary.opacity(0.72))

                        Text(preset.title)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? Color.cyan.opacity(0.14) : Color.primary.opacity(0.045))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.cyan.opacity(0.55) : Color.primary.opacity(0.06),
                                lineWidth: isSelected ? 1.1 : 0.6
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

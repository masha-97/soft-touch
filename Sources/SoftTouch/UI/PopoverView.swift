import SwiftUI

/// Main menu bar popover container for Soft Touch.
struct PopoverView: View {
    @ObservedObject var settings: TrackpadSettings
    @ObservedObject var engine: SoftTouchEngine
    let onToggleLaunchAtLogin: (Bool) -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(spacing: 13) {
            // Header
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.17, green: 0.24, blue: 0.36), Color(red: 0.14, green: 0.31, blue: 0.39)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 26, height: 26)
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.72, green: 0.96, blue: 1.0))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Soft Touch")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text("Force Touch 触控力度调节")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: $settings.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(.cyan)
            }

            // 1:1 Interactive Hardware Trackpad Visualization
            TrackpadHardwareView(engine: engine, settings: settings)

            // Quick Presets Strip
            PresetStripView(settings: settings) { preset in
                if preset != .standard {
                    engine.triggerPreviewPulse()
                }
            }

            // Fine-grained Sliders & Mode Toggles
            ControlsSectionView(settings: settings, engine: engine)

            // Footer
            HStack(spacing: 10) {
                Toggle(isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { newValue in
                        settings.launchAtLogin = newValue
                        onToggleLaunchAtLogin(newValue)
                    }
                )) {
                    Text("开机自启动")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)

                Spacer()

                Button {
                    engine.triggerPreviewPulse()
                } label: {
                    Label("试触", systemImage: "dot.radiowaves.left.and.right")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    onQuit()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("退出 Soft Touch")
            }
            .padding(.top, 2)
        }
        .padding(16)
        .frame(width: 368)
        .fixedSize(horizontal: false, vertical: true)
    }
}

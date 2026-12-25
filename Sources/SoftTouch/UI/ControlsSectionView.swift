import SwiftUI

/// Fine-grained stepless sliders and switches for pressure threshold and haptic strength.
struct ControlsSectionView: View {
    @ObservedObject var settings: TrackpadSettings
    @ObservedObject var engine: SoftTouchEngine

    var body: some View {
        VStack(spacing: 12) {
            // Accessibility notice when custom haptic or light-click needs permission to listen for clicks
            if settings.isEnabled && (!settings.silentClick || settings.lightClickEnabled) && !engine.hasAccessibilityPermission {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.orange)

                    Text("需要「辅助功能」权限以监听点击并触发自定义震动反馈")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    Button("去授权") {
                        engine.requestAccessibilityPermission()
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.7)
                )
            }

            // Trigger Pressure Slider
            VStack(spacing: 5) {
                HStack {
                    Label("按压触发力度", systemImage: "gauge.with.dots.needle.33percent")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Text("\(Int(settings.pressureThreshold))")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Slider(value: $settings.pressureThreshold, in: 35...180, step: 1)
                    .tint(.cyan)
                    .disabled(!settings.isEnabled || !settings.lightClickEnabled)

                HStack {
                    Text("极轻")
                    Spacer()
                    Text("标准")
                }
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
            }
            .opacity(settings.isEnabled && settings.lightClickEnabled ? 1.0 : 0.45)

            // Haptic Feedback Intensity Slider
            VStack(spacing: 5) {
                HStack {
                    Label("震动反馈强度", systemImage: "waveform.path")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Text(settings.silentClick ? "已静音" : "\(Int(settings.hapticStrength * 100))%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(settings.silentClick ? Color.cyan : .secondary)
                }

                Slider(
                    value: $settings.hapticStrength,
                    in: 0.0...1.0,
                    step: 0.02,
                    onEditingChanged: { editing in
                        if !editing && settings.isEnabled && !settings.silentClick {
                            engine.triggerPreviewPulse()
                        }
                    }
                )
                .tint(.cyan)
                .disabled(!settings.isEnabled || settings.silentClick)

                HStack {
                    Text("微弱")
                    Spacer()
                    Text("清脆")
                }
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
            }
            .opacity(settings.isEnabled && !settings.silentClick ? 1.0 : 0.45)

            // Quick Toggles Row
            HStack(spacing: 10) {
                Toggle(isOn: $settings.lightClickEnabled) {
                    Text("轻触点击")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(!settings.isEnabled)

                Spacer()

                Toggle(isOn: $settings.silentClick) {
                    Text("静音模式")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(!settings.isEnabled)
            }
            .padding(.top, 2)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
        )
    }
}

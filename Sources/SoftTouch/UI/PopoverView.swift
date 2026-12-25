import SwiftUI

enum PopoverTab: String, CaseIterable {
    case trackpad = "触控力度"
    case scale = "电子秤"

    var icon: String {
        switch self {
        case .trackpad: return "hand.tap.fill"
        case .scale:    return "scalemass.fill"
        }
    }
}

/// Main menu bar popover container for Soft Touch.
struct PopoverView: View {
    @ObservedObject var settings: TrackpadSettings
    @ObservedObject var engine: SoftTouchEngine
    let onToggleLaunchAtLogin: (Bool) -> Void
    let onQuit: () -> Void

    @State private var activeTab: PopoverTab = .trackpad

    private var requiresAccessibilityGate: Bool {
        settings.isEnabled && !settings.silentClick && !engine.hasAccessibilityPermission
    }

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

            // Mode Switcher: Trackpad Force vs Digital Scale
            HStack(spacing: 6) {
                ForEach(PopoverTab.allCases, id: \.self) { tab in
                    let selected = activeTab == tab
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            activeTab = tab
                        }
                        engine.setScaleMode(tab == .scale)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 11, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selected ? Color.cyan.opacity(0.16) : Color.primary.opacity(0.001))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(selected ? Color.cyan.opacity(0.45) : Color.clear, lineWidth: 0.9)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )

            if activeTab == .scale {
                ScaleModeView(engine: engine)
            } else {
                // 1:1 Interactive Hardware Trackpad Visualization
                TrackpadHardwareView(engine: engine, settings: settings)

                if requiresAccessibilityGate {
                    // Mandatory onboarding gate so new users never get a silent/broken trackpad before granting permission
                    AccessibilityGateView(
                        onAuthorize: {
                            engine.requestAccessibilityPermission()
                        },
                        onUseSilentOnly: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                settings.apply(preset: .silent)
                            }
                        }
                    )
                } else {
                    // Quick Presets Strip
                    PresetStripView(settings: settings) { preset in
                        if preset != .standard {
                            engine.triggerPreviewPulse()
                        }
                    }

                    // Fine-grained Sliders & Mode Toggles
                    ControlsSectionView(settings: settings, engine: engine)
                }
            }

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

private struct AccessibilityGateView: View {
    let onAuthorize: () -> Void
    let onUseSilentOnly: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.orange)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("首次使用请先开启「辅助功能」权限")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("未授权前不会接管原厂震动，授权后自动生效无需重启")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 6) {
                Label("点击下方按钮打开「系统设置 → 隐私与安全性 → 辅助功能」", systemImage: "1.circle.fill")
                Label("找到 Soft Touch 并打开右侧开关即可立即解锁全部档位", systemImage: "2.circle.fill")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )

            Button(action: onAuthorize) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                    Text("立即前往授权")
                        .font(.system(size: 12, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan)

            HStack {
                HStack(spacing: 5) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("正在等待授权…")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button("暂不授权，仅用静音模式", action: onUseSilentOnly)
                    .font(.system(size: 10.5))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.8)
        )
    }
}

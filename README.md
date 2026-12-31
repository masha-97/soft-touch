<p align="center">
  <img src="Assets/AppIcon_preview.png" width="128" height="128" alt="Soft Touch App Icon" />
</p>

<h1 align="center">Soft Touch</h1>

<p align="center">
  <strong>A native macOS menu bar utility with a 1:1 hardware-accurate interactive Force Touch trackpad UI for customizing click pressure and haptic feedback.</strong><br/>
  一款拥有 1:1 实体触控板实时可视化界面的 macOS 原生菜单栏工具，用于自由调节触控板按压触发力度、震动反馈强度与静音点击。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-blue?logo=apple" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-orange?logo=swift" alt="Swift 5.9+" />
  <img src="https://img.shields.io/badge/Dependencies-Zero-brightgreen" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/License-MIT-lightgrey" alt="MIT License" />
</p>

---

## Features / 核心特性

- **1:1 Hardware-Accurate Interactive Trackpad UI / 1:1 硬件级可视化触控板**
  - Reads your real MacBook trackpad's exact physical sensor dimensions (`MTDeviceGetSensorSurfaceDimensions`) and mirrors its true aspect ratio in an anodized-aluminum + frosted-glass deck.
  - Displays live multi-touch finger contact positions, pressure-responsive glow, concentric haptic ripple rings, and a real-time force pressure gauge with a threshold calibration needle.
  - Click anywhere directly on the virtual trackpad deck to audition your current haptic strength immediately.
- **One-Click Presets / 四档预设一键切换**
  - **极轻 (Feather)** — Ultra-light click threshold with whisper-soft haptic feedback.
  - **轻柔 (Soft)** — Balanced light click and gentle tactile tap.
  - **静音 (Silent)** — Light click threshold with Taptic Engine actuation fully silenced.
  - **标准 (Standard)** — Cleanly bypasses custom actuation and restores Apple's default feel.
- **Stepless Precision Controls / 无级精细调节**
  - Continuously adjust **Trigger Pressure Threshold (35–180)** and **Haptic Feedback Intensity (0%–100%)**, plus quick toggles for **Light Click** and **Silent Mode**.
- **Built-in Force Touch Digital Scale / 内置触控板电子秤**
  - Switch to the **电子秤 (Scale)** tab to turn your 1:1 trackpad panel into a real-time digital gram scale (`g` / `oz`) powered directly by Apple's Force Touch pressure sensor.
  - Supports **one-click Tare (去皮归零)**, **EMA smoothing**, **peak weight tracking**, and automatic light-click pause while weighing.
- **Zero-Dependency Native Swift / 零第三方依赖、极致轻量**
  - Pure Swift + SwiftUI + AppKit with a safe runtime `dlopen` bridge to macOS `MultitouchSupport.framework`.
  - Zero UI rendering overhead while the popover is closed.
  - Safely restores system Force Touch defaults automatically on quit, disable, or termination signals (`SIGTERM`/`SIGINT`).
- **Native Launch at Login / 原生开机自启动**
  - Uses Apple's `SMAppService.mainApp` for clean macOS Launch at Login integration and dynamic menu bar status icons.

---

## Requirements / 运行环境

- macOS 14.0 (Sonoma) or later
- MacBook with built-in Force Touch trackpad (Apple Silicon / Intel) or Magic Trackpad 2 / 3
- **Accessibility permission (辅助功能权限)** is required on first launch so Soft Touch can listen for trackpad clicks with zero latency (`CGEventTap`) and deliver custom stepless haptic feedback.
  - Before permission is granted, Soft Touch automatically opens an onboarding prompt and **preserves Apple's native trackpad feel** (never leaving your trackpad stuck silent).
  - Once toggled on in **System Settings → Privacy & Security → Accessibility**, Soft Touch unlocks automatically within 1.5 seconds — **no restart required**.
  - Pure **Silent Mode (静音模式)** can also be used without Accessibility permission.

---

## Install / 安装方式

### Option 1: One-Line Install (Recommended · Zero Gatekeeper Prompt / 一键安装 · 免编译免弹窗)

```bash
curl -fsSL https://raw.githubusercontent.com/masha-97/soft-touch/main/scripts/install.sh | bash
```

Downloads the latest prebuilt release, installs to `/Applications/Soft Touch.app`, clears quarantine attributes, and launches immediately.

### Option 2: Download DMG / ZIP from GitHub Releases (手动下载安装包)

Download `Soft-Touch-v1.0.0-arm64.dmg` or `Soft-Touch-arm64.zip` from the [**Releases**](https://github.com/masha-97/soft-touch/releases) page and drag **Soft Touch.app** into `/Applications`.

> **Gatekeeper Note / 未公证放行提示**：Because this open-source app is ad-hoc signed without a paid Apple Developer ID, if macOS says the app cannot be verified or is damaged when downloaded via browser, run this single command once:
> ```bash
> xattr -cr "/Applications/Soft Touch.app"
> ```
> Or go to **System Settings → Privacy & Security** and click **Open Anyway (仍要打开)**.

### Option 3: Build from Source (开发者源码编译)

```bash
git clone https://github.com/masha-97/soft-touch.git
cd soft-touch

# Build and install directly to /Applications/Soft Touch.app
chmod +x scripts/build-app.sh
INSTALL_TO_APPLICATIONS=1 ./scripts/build-app.sh
```

---

## Architecture / 项目架构

```text
Sources/SoftTouch/
├── SoftTouchApp.swift              # App lifecycle, NSStatusItem, popover & right-click menu
├── Models/
│   ├── TouchModels.swift           # Live contacts, haptic ripples, physical trackpad metadata
│   └── TrackpadSettings.swift      # Presets & UserDefaults persistence
├── Engine/
│   ├── MultitouchBridge.swift      # Safe runtime dlopen bridge to MultitouchSupport.framework
│   ├── SoftTouchEngine.swift       # Pressure threshold state machine, haptic actuation & CGEvent
│   └── LaunchAtLoginManager.swift  # SMAppService.mainApp Launch at Login wrapper
└── UI/
    ├── PopoverView.swift           # Main popover layout
    ├── TrackpadHardwareView.swift  # 1:1 interactive Force Touch trackpad + live force gauge
    ├── PresetStripView.swift       # Feather / Soft / Silent / Standard preset strip
    └── ControlsSectionView.swift   # Stepless pressure & haptic sliders + permission notice
```

---

## Acknowledgements / 致谢

Thanks to the [LINUX DO](https://linux.do) community.
感谢 [LINUX DO](https://linux.do) 社区。

## License

Released under the [MIT License](LICENSE).

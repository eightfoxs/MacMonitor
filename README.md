# MacMonitor

<p align="left">
  <strong>English</strong> | <a href="README_CN.md">简体中文</a>
</p>

<p align="left">
  <img alt="Platform" src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple">
  <img alt="Arch" src="https://img.shields.io/badge/Apple%20Silicon-M1%20%7C%20M2%20%7C%20M3%20%7C%20M4%2B-d4a24c">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white">
  <img alt="Dependencies" src="https://img.shields.io/badge/Dependencies-Zero-38a169">
  <img alt="License" src="https://img.shields.io/badge/License-GPL--3.0-blue">
</p>

A lightweight, native macOS system monitor and fan controller built for **Apple Silicon (M1 / M2 / M3 / M4+)** in pure Swift, SwiftUI, AppKit, and IOKit — with **zero third-party dependencies**.

---

## Features

- **Real-Time Dashboard**: System health score & dynamic orb, CPU utilization with per-core P/E bars, GPU utilization, memory usage & pressure state, CPU/GPU temperature & power (W), disk free space & real-time read/write throughput, mirrored upload/download network sparkline, and fan RPM.
- **Unobtrusive Menu Bar & Popover**: Customize which metrics appear in the menu bar; closing the main window automatically hides the Dock icon and pauses expensive process scanning. Click the status icon for a compact summary popover with quick fan controls.
- **Apple Silicon Fan Control**: Five modes — **Auto / Balanced / Strong / Full / Custom (30%–100%)** — using immediate ramp-up, gradual cool-down smoothing, and 3°C hysteresis so fans still return to silent stop at low temperatures.
- **One-Click File Cache Purge**: Optional manual trigger for `/usr/sbin/purge` directly from the Memory card.
- **Grouped Process Monitor**: Automatically groups helper/renderer child processes under their responsible app, supports sorting by Name / Memory / CPU / Power / PID, live search, a smooth custom scrollbar, and Quit / Force Quit confirmation dialogs.
- **Customizable Appearance & Layout**: System / Light (warm paper glass) / Dark (warm amber glass) themes, drag-to-reorder & toggleable dashboard cards, configurable refresh interval (1s / 2s / 3s / 5s), and Launch at Login.

---

## Requirements

- **Chip**: Apple Silicon (M1 / M2 / M3 / M4 series and newer)
- **OS**: macOS 14.0 (Sonoma) or later
- **Fanless Macs (e.g. MacBook Air)**: All monitoring and cache purge features work normally; the Fan card automatically displays "无风扇" (No fan).

---

## Installation & Building

### 1. Run a Pre-Built `.dmg` / `.app`

1. Download the latest `MacMonitor-v*-arm64.dmg` from [Releases](https://github.com/eightfoxs/MacMonitor/releases), open it, and drag `MacMonitor.app` into **Applications**.
2. **If macOS warns that the app is damaged or from an unidentified developer** (unsigned / ad-hoc builds), remove the quarantine attribute once in Terminal:
   ```bash
   xattr -cr /Applications/MacMonitor.app
   ```
3. To enable **manual fan control** or **memory cache purge**, click **启用 (Enable)** on the Fan card (or go to **Settings › Fan**) and authorize installing the lightweight helper daemon.

### 2. Build from Source

No Xcode project is required — build directly with the provided script or Swift Package Manager:

```bash
# Build into build/MacMonitor.app (ad-hoc signed)
./build.sh

# Build and launch immediately
./build.sh run

# Build, install to /Applications, and launch (recommended for Launch at Login)
./build.sh install

# Build and package a drag-to-Applications DMG (build/MacMonitor-v*-arm64.dmg)
./build.sh dmg
```

Optional Developer ID signing:

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./build.sh
```

Build and run tests with SwiftPM:

```bash
swift build
swift test
```

Regenerate `Resources/AppIcon.icns` (pure CoreGraphics, no external tools required):

```bash
swift Scripts/generate_icon.swift
```

---

## Architecture

```text
Sources/
├── Shared/          # AppleSMC IOKit wrapper & minimal XPC protocol (MacMonitorShared)
├── FanHelper/       # Privileged LaunchDaemon (SMC fan writes, failsafe watchdog, purge)
└── MacMonitor/
    ├── Model/       # AppSettings, background MetricsCollector/MetricsStore, FanControl, Installer
    ├── Sensors/     # CPU, GPU, Memory, Disk, Network, IOReport Power, SMC Thermal, Process samplers
    └── UI/          # Dashboard cards, lightweight Path charts, process table, popover, settings
Tests/
└── MacMonitorTests/ # Unit tests (SMC 80-byte ABI, curves, health score, formatters, power units)
```

---

## Security & Privacy

Monitoring runs completely unprivileged and **100% locally** — no network requests, no telemetry, no third-party SDKs.

Only when you opt in to fan speed overrides or `/usr/sbin/purge` does MacMonitor install `com.macmonitor.MacMonitor.FanHelper` to `/Library/PrivilegedHelperTools`:

- **Minimal XPC Interface**: Only 4 fixed calls (`version`, `setSpeed`, `restoreAutomatic`, `purgeMemory` with cooldown rate limiting). No arbitrary SMC write or shell execution endpoint exists.
- **TOCTOU-Hardened Installer**: Verifies the helper binary's SHA-256 digest under root before activation and writes the LaunchDaemon plist directly without user-writable temporary files.
- **Five-Layer Fan Safety Failsafe**: Control immediately reverts to macOS automatic management on app exit/crash, 30s watchdog timeout, system sleep, `SIGTERM`/`SIGINT`, or leftover manual state on helper startup.
- **One-Click Uninstall**: Remove the daemon and plist completely anytime from **Settings › Fan › Uninstall**.

See [SECURITY.md](SECURITY.md) for the full threat model and vulnerability reporting instructions.

---

## Acknowledgments

MacMonitor is written from scratch in Swift with zero external libraries, while several low-level macOS hardware protocols and system-integration techniques were informed by the following open-source projects and community research:

- [exelban/stats](https://github.com/exelban/stats) & [SMCKit](https://github.com/beltex/SMCKit) — AppleSMC kernel `SMCKeyData_t` structure layout and key conventions
- [macos-smc-fan](https://github.com/agoodkind/macos-smc-fan) & FanBar — Apple Silicon SMC manual fan unlock sequence (`Ftst` / `F{n}Md` / `F{n}Tg`)
- [macmon](https://github.com/vladkens/macmon) — `libIOReport` `Energy Model` channel usage for sudo-free Apple Silicon power metrics
- [smcFanControl](https://github.com/hholtmann/smcFanControl) — LaunchDaemon helper installation pattern for self-built apps

---

## Contributing

Bug reports, PRs, and Apple Silicon M3 / M4 / M5+ sensor compatibility reports are very welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) to get started.

## License

Released under the [GNU General Public License v3.0](LICENSE).

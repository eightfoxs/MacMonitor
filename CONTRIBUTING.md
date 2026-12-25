# Contributing to MacMonitor

Thank you for your interest in contributing to MacMonitor!

## Design Principles

- **Zero third-party dependencies**: Pure Swift, SwiftUI, AppKit, IOKit, and Darwin APIs.
- **Low idle footprint**: All sensor/process sampling runs off the main thread; expensive process scanning pauses when the dashboard is hidden or occluded.
- **Safety first for SMC & privileged code**: Keep the XPC protocol surface minimal, fail closed back to macOS automatic fan control, and never expose arbitrary SMC writes.

## Development Setup

### Requirements

- Apple Silicon Mac (M1 / M2 / M3 / M4+)
- macOS 14.0 (Sonoma) or newer
- Xcode Command Line Tools (Swift 5.10+)

### Build & Test

```bash
# Run unit tests via SwiftPM
swift test

# Build SwiftPM executables
swift build

# Build and sign the .app bundle (outputs to build/MacMonitor.app)
./build.sh

# Build and launch immediately
./build.sh run
```

### Project Layout

```text
Sources/
├── Shared/          # Shared SMC wrapper and XPC protocol (MacMonitorShared)
├── FanHelper/       # Privileged LaunchDaemon for SMC fan writes & purge
└── MacMonitor/
    ├── Model/       # Settings, MetricsStore (background collector), FanControl, Installer
    ├── Sensors/     # CPU, GPU, Memory, Disk, Network, Power, Thermal, Process samplers
    └── UI/          # Dashboard cards, charts, process list, menu bar popover, settings
Tests/
└── MacMonitorTests/ # Unit tests for SMC ABI, curves, health score, formatters, units
Scripts/
└── generate_icon.swift # Pure CoreGraphics ICNS icon generator
```

## Testing Hardware Sensors (M3 / M4 / M5+)

MacMonitor dynamically enumerates Apple Silicon SMC temperature keys (`Tp*`, `Te*`, `Tg*`) at startup and falls back to a known candidate list if enumeration is unavailable. If a chip generation shows `--` or unexpected values, please open an issue using the **Apple Silicon Sensor & Fan Compatibility** template.

## Submitting Pull Requests

1. Fork the repository and create a topic branch from `main`.
2. Ensure `swift test` and `./build.sh` pass cleanly.
3. Keep changes focused and consistent with the existing Swift style.
4. For changes touching `FanHelper` or `FanHelperProtocol`, bump `FanHelperInfo.version` if behavior changes and describe the manual test performed on hardware.

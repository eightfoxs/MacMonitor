# Changelog

All notable changes to MacMonitor will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- Dynamic AppleSMC key enumeration (`#KEY` + `cmdReadIndex`) in `ThermalSampler` for automatic M1 / M2 / M3 / M4 / M5+ thermal sensor discovery.
- Unit test suite (`Tests/MacMonitorTests`) covering 80-byte `SMCKeyData` ABI layout, FourCC encoding, fan curve interpolation, health score, power unit scaling, formatters, and row layout.
- Optional `SIGN_IDENTITY` support in `build.sh` and `FanHelperInfo.signingTeamID` hook for Developer ID XPC code-signing validation.
- Retry connection button in Fan Settings when the helper is temporarily unresponsive.
- Open-source repository documentation (`LICENSE`, `README.md`, `README_CN.md`, `SECURITY.md`, `CONTRIBUTING.md`, GitHub Actions CI, and issue/PR templates).

### Changed
- Moved all IOKit / Mach / `proc` / filesystem sampling off `@MainActor` onto a dedicated background collector queue (`MetricsCollector`) for smoother scrolling and UI responsiveness.
- Extracted `ProcessRowView` so hovering process rows no longer re-filters/re-sorts the entire list, precomputed `isTerminable` during sampling, and switched `IconCache` to bounded `NSCache`.
- Hardened `FanHelperInstaller` against TOCTOU attacks by eliminating the temporary plist file, staging under root, verifying SHA-256 of the helper binary before activation, waiting for `launchctl bootout`, and fixing the uninstall prompt text.
- Made `FanDriver.enableManual` cooperatively cancellable on system sleep or `SIGTERM`, added `Ftst` leftover check to `isManual`, restricted wake resume to `kIOMessageSystemHasPoweredOn`, and rate-limited `purgeMemory`.
- Switched `DiskSampler`, `NetworkSampler`, `PowerSampler`, and 5-minute temperature peak tracking to monotonic `systemUptime` timestamps.
- Guarded `DebugSnapshot` behind `#if DEBUG`.

### Fixed
- Fixed potential unsigned subtraction underflow crash in `MemorySampler` when `purgeable_count > internal_page_count`.
- Fixed huge disk I/O rate spike in `DiskSampler` when ejecting/unplugging external drives by diffing counters per `IORegistryEntry` ID.
- Fixed potential 32-bit tick wrap overflow trap in `CPUSampler`.
- Fixed `ProcessSampler` PID reuse cache staleness, inaccessible root-owner fallback pollution, unsigned counter underflow, and replaced static `@_silgen_name` binding with safe `dlsym` lookup.
- Fixed `PowerSampler` `dlopen` handle leak on init failure, negative energy deltas, and micro-joule Unicode (`\u{00B5}J` / `\u{03BC}J`) and `"J"` unit scaling.
- Fixed silent loss of custom fan mode errors in `FanCard` and improved dual-fan narrow layout sizing.
- Fixed `FanControl` optimistic `target` clearing on failed `restoreAutomatic`, debounced fixed-speed slider writes, and tolerated transient single-tick missing temperature samples.
- Fixed double process scan / empty list delay on dashboard launch, `Format.bootDate` repeated `DateFormatter` allocation, `WeightedRow` zero-weight division guard, `MenuBarPanel` color scheme sync, and `GeneralSettings` Login Item status refresh.

## [0.2.0]

### Added
- Real-time dashboard with Health score & orb, CPU per-core P/E bars, GPU utilization, Memory & pressure, CPU/GPU temperature & system power, Disk space & I/O, mirrored Network sparkline, and Fan RPM.
- Menu bar status item and lightweight popover with quick fan control.
- 5 fan control modes (Auto, Balanced, Strong, Full, Custom 30%–100%) via privileged `FanHelper` daemon with 5-layer automatic failsafe.
- One-click file cache purge (`/usr/sbin/purge`).
- Grouped process monitor with sorting, search, custom draggable scrollbar, and quit / force-quit confirmation.
- Warm light/dark glass themes, customizable card ordering/visibility, configurable refresh interval, and Launch at Login (`SMAppService`).

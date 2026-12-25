# Security Policy

## Privileged Helper Architecture

MacMonitor runs as a regular unprivileged user application for all monitoring features. Root privileges are **only** required if you explicitly opt in to:

1. **Manual fan speed control** (writing AppleSMC fan keys `F{n}Md`, `F{n}Tg`, and `Ftst`), or
2. **File cache purge** (executing `/usr/sbin/purge`).

When enabled, MacMonitor installs a lightweight LaunchDaemon (`com.macmonitor.MacMonitor.FanHelper`) into `/Library/PrivilegedHelperTools`.

### Security Controls

- **Minimal XPC Surface**: The daemon exposes only 4 fixed XPC methods (`version`, `setSpeed`, `restoreAutomatic`, `purgeMemory`). Arbitrary SMC writes and arbitrary command execution are never exposed.
- **Purge Rate Limiting**: `purgeMemory` enforces a cooldown interval inside the daemon to prevent cache-flush abuse.
- **TOCTOU-Hardened Installation**: Before elevating with administrator privileges, the installer computes the SHA-256 digest of the bundled helper binary and serializes the LaunchDaemon plist in memory. Under `root`, the helper is staged in a root-owned directory and its SHA-256 hash is verified before activation; no user-writable temporary plist file is used.
- **Five-Layer Fan Safety Failsafe**: The helper immediately hands fan control back to macOS automatic management if:
  1. The app exits cleanly or crashes (XPC disconnect);
  2. No command is received for 30 seconds (watchdog timeout);
  3. The system prepares to enter sleep (`kIOMessageSystemWillSleep`);
  4. The daemon receives `SIGTERM` / `SIGINT` (uninstall or shutdown);
  5. The daemon detects leftover manual mode (`F{n}Md == 1` or `Ftst == 1`) on startup.

### Signing Note (Ad-hoc vs. Developer ID)

- **Local / Ad-hoc Builds**: By default, `./build.sh` signs binaries with an ad-hoc signature (`-`). Under ad-hoc signing, `NSXPCConnection.setCodeSigningRequirement` can only validate the bundle identifier (`identifier "com.macmonitor.MacMonitor"`).
- **Signed Distribution Builds**: If you distribute signed releases with an Apple Developer ID certificate, set `FanHelperInfo.signingTeamID` in `Sources/Shared/FanHelperProtocol.swift` to your Apple Team ID and build with:
  ```bash
  SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./build.sh
  ```
  This upgrades XPC client validation to verify `anchor apple generic` and `certificate leaf[subject.OU]`.

## Reporting a Vulnerability

If you discover a security vulnerability (especially involving privilege escalation, XPC validation, installer scripts, or SMC safety), please **do not** open a public issue.

Instead, report it privately via **GitHub Security Advisories** in this repository, including:

- Affected version / commit hash;
- macOS version and Apple Silicon model;
- Reproduction steps or proof of concept.

We will acknowledge receipt promptly and coordinate a fix before public disclosure.

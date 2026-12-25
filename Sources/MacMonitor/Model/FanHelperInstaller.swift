import CryptoKit
import Foundation
#if canImport(MacMonitorShared)
import MacMonitorShared
#endif

/// 安装 / 卸载 root 助手（风扇控制 + 内存清理）。
///
/// 没有开发者证书，不能用 SMAppService 注册守护进程（ad-hoc 签名的助手无法通过校验），
/// 所以和 smcFanControl 一样，用管理员密码把助手复制到系统目录并交给 launchd。
enum FanHelperInstaller {
    struct Cancelled: Error {}

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: FanHelperInfo.launchdPlist)
            && FileManager.default.fileExists(atPath: FanHelperInfo.installedBinary)
    }

    /// App 包里自带的助手
    static var bundledHelper: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Library/LaunchServices/\(FanHelperInfo.label)")
    }

    static func install() async throws {
        let helperPath = bundledHelper.path
        guard FileManager.default.isExecutableFile(atPath: helperPath) else {
            throw Failure(description: "App 包里缺少助手程序，请用 build.sh 重新编译")
        }
        guard !helperPath.contains(where: { $0 == "\n" || $0 == "\r" || $0 == "\0" }) else {
            throw Failure(description: "应用路径包含非法控制字符")
        }

        // 在弹出密码框之前计算助手二进制的 SHA-256 并在内存中序列化 plist，
        // 避免在临时目录落盘可被篡改的文件，同时在 root 权限复制后校验哈希防止 TOCTOU 替换。
        let helperData = try Data(contentsOf: bundledHelper)
        let expectedSHA256 = SHA256.hash(data: helperData).map { String(format: "%02x", $0) }.joined()
        let plistData = try PropertyListSerialization.data(fromPropertyList: launchdPlist, format: .xml, options: 0)
        let plistBase64 = plistData.base64EncodedString()

        let label = FanHelperInfo.label
        let stagingBin = "/Library/PrivilegedHelperTools/.installing.\(label)"
        let stagingPlist = "/Library/LaunchDaemons/.installing.\(label).plist"
        let cleanupLegacy = legacyCleanupCommands
        let script = """
        \(cleanupLegacy)\
        /bin/launchctl bootout system/\(label) 2>/dev/null || true; \
        for _ in 1 2 3 4 5 6 7 8 9 10; do /bin/launchctl print system/\(label) >/dev/null 2>&1 || break; /bin/sleep 0.2; done; \
        /bin/mkdir -p /Library/PrivilegedHelperTools && \
        /usr/bin/install -o root -g wheel -m 755 \(quote(helperPath)) \(quote(stagingBin)) && \
        (printf '%s  %s\\n' '\(expectedSHA256)' \(quote(stagingBin)) | /usr/bin/shasum -a 256 -c - >/dev/null || { /bin/rm -f \(quote(stagingBin)); exit 1; }) && \
        /bin/mv -f \(quote(stagingBin)) \(quote(FanHelperInfo.installedBinary)) && \
        umask 022 && \
        printf '%s' '\(plistBase64)' | /usr/bin/base64 -d > \(quote(stagingPlist)) && \
        /usr/sbin/chown root:wheel \(quote(stagingPlist)) && \
        /bin/chmod 644 \(quote(stagingPlist)) && \
        /bin/mv -f \(quote(stagingPlist)) \(quote(FanHelperInfo.launchdPlist)) && \
        /bin/launchctl bootstrap system \(quote(FanHelperInfo.launchdPlist))
        """
        try await runAsAdmin(script, prompt: "MacMonitor 需要安装系统助手（风扇控制、内存清理）。")
    }

    static func uninstall() async throws {
        let label = FanHelperInfo.label
        let cleanupLegacy = legacyCleanupCommands
        // bootout 会发 SIGTERM，助手退出前把风扇交还系统
        let script = """
        \(cleanupLegacy)\
        /bin/launchctl bootout system/\(label) 2>/dev/null || true; \
        /bin/rm -f \(quote(FanHelperInfo.installedBinary)) \(quote(FanHelperInfo.launchdPlist))
        """
        try await runAsAdmin(script, prompt: "MacMonitor 需要卸载系统助手。")
    }

    private static var legacyCleanupCommands: String {
        FanHelperInfo.legacyLabels.map { legacy in
            let bin = "/Library/PrivilegedHelperTools/\(legacy)"
            let plist = "/Library/LaunchDaemons/\(legacy).plist"
            return "/bin/launchctl bootout system/\(legacy) 2>/dev/null; /bin/rm -f \(quote(bin)) \(quote(plist)); "
        }.joined()
    }

    private static var launchdPlist: [String: Any] {
        [
            "Label": FanHelperInfo.label,
            "ProgramArguments": [FanHelperInfo.installedBinary],
            "MachServices": [FanHelperInfo.label: true],
            "RunAtLoad": true,
            // 异常退出时 launchd 重新拉起，启动时会检查并恢复自动
            "KeepAlive": ["SuccessfulExit": false],
            "ProcessType": "Interactive",
        ]
    }

    /// 弹出系统的管理员密码框执行 shell 命令
    private static func runAsAdmin(_ shell: String, prompt: String) async throws {
        let escaped = escapeAppleScript(shell)
        let escapedPrompt = escapeAppleScript(prompt)
        let source = "do shell script \"\(escaped)\" with prompt \"\(escapedPrompt)\" with administrator privileges"

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", source]
            let stderr = Pipe()
            process.standardError = stderr
            process.standardOutput = FileHandle.nullDevice
            process.terminationHandler = { process in
                let message = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                if process.terminationStatus == 0 {
                    continuation.resume()
                } else if message.contains("-128") {
                    continuation.resume(throwing: Cancelled())
                } else {
                    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: Failure(description: text.isEmpty ? "安装失败" : text))
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    private static func escapeAppleScript(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }

    /// 单引号包裹，路径里的单引号转义成 '\''
    private static func quote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

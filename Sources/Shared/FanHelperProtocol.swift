import Foundation

/// App 与 root 助手之间的约定。两边都编译这个文件。
/// 助手最早只管风扇，后来加了内存清理，标识沿用 FanHelper 以免重复安装。
public enum FanHelperInfo {
    public static let appBundleID = "com.macmonitor.MacMonitor"
    public static let label = "com.macmonitor.MacMonitor.FanHelper"
    /// 旧版（0.1）助手标识，安装或卸载新版时顺带清理，避免残留旧守护进程
    public static let legacyLabels = ["local.admin.MacMonitor.FanHelper"]
    /// 助手逻辑有变化时加 1，App 发现版本不一致会提示重新安装
    public static let version = 3
    public static let installedBinary = "/Library/PrivilegedHelperTools/\(label)"
    public static let launchdPlist = "/Library/LaunchDaemons/\(label).plist"
    /// 若使用 Apple Developer ID 签名发布，可在编译期配置 Team ID（如 -DTEAM_ID_SIGNED 或替换此处）
    /// 以启用 `anchor apple generic` + `certificate leaf[subject.OU]` 强校验；
    /// 本地 ad-hoc 签名下仅能校验 identifier。
    public static let signingTeamID: String? = nil
    public static var clientRequirement: String {
        if let teamID = signingTeamID, !teamID.isEmpty {
            return "anchor apple generic and identifier \"\(appBundleID)\" and certificate leaf[subject.OU] = \"\(teamID)\""
        }
        return "identifier \"\(appBundleID)\""
    }
    /// 超过这么久没收到 App 的指令就交还系统控制（App 每个刷新周期都会发一次）
    public static let watchdogTimeout: TimeInterval = 30
    /// 两次 purge 之间的最小冷却间隔，防止高频调用引起系统 I/O 抖动
    public static let purgeCooldown: TimeInterval = 5

    /// 调试用：助手以用户级 LaunchAgent 运行时，App 不加 .privileged 去连接
    public static var useUserDomain: Bool { ProcessInfo.processInfo.environment["MACMONITOR_FANHELPER_USER"] != nil }
}

/// 接口刻意收窄：只能设置转速、恢复自动、清理内存，不暴露任意 SMC 写入或命令执行。
@objc public protocol FanHelperProtocol {
    func version(reply: @escaping (Int) -> Void)
    /// fraction 是相对最高转速的比例（0~1），助手会限制在每个风扇的最低~最高转速之间。
    /// reply 为 nil 表示成功，否则是错误说明。
    func setSpeed(_ fraction: Double, reply: @escaping (String?) -> Void)
    func restoreAutomatic(reply: @escaping (String?) -> Void)
    /// 运行 /usr/sbin/purge 清空文件缓存。reply 为 nil 表示成功（版本 2 起）
    func purgeMemory(reply: @escaping (String?) -> Void)
}

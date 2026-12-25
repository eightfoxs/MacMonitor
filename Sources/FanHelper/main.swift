import Foundation
import IOKit
import IOKit.pwr_mgt
import os
#if canImport(MacMonitorShared)
import MacMonitorShared
#endif

/// root 助手（风扇控制 + 内存清理）：由 launchd 以 LaunchDaemon 启动，通过 XPC 接收 MacMonitor 的指令。
///
/// 安全兜底（任何一条触发都交还系统自动控制）：
///   - 最后一个 App 连接断开（退出、崩溃）
///   - 超过 30 秒没收到指令（App 卡死）
///   - 系统即将睡眠（手动模式带过睡眠可能让 SMC 拒绝后续写入）
///   - 收到 SIGTERM（卸载、关机）
///   - 启动时发现风扇停在手动模式（上次异常退出）
final class FanHelperService: NSObject, NSXPCListenerDelegate, FanHelperProtocol {
    private let log = Logger(subsystem: FanHelperInfo.label, category: "service")
    private let listener: NSXPCListener
    /// 所有 SMC 操作都在这个串行队列上
    private let queue = DispatchQueue(label: "\(FanHelperInfo.label).smc")
    /// purge 可能要跑好几秒，单独排队，不耽误风扇指令
    private let purgeQueue = DispatchQueue(label: "\(FanHelperInfo.label).purge")
    private var driver: FanDriver?
    private var connections = 0
    private var lastCommand = Date()
    private var watchdog: DispatchSourceTimer?
    /// 供主线程休眠/关机回调立即打断队列上的解锁等待，避免阻塞 IOAllowPowerChange
    private let stateLock = NSLock()
    private var isSleeping = false
    private var isShuttingDown = false
    private var lastPurgeAt: TimeInterval = 0

    private func shouldAbortSMC() -> Bool {
        stateLock.withLock { isSleeping || isShuttingDown }
    }

    init(machServiceName: String) {
        listener = NSXPCListener(machServiceName: machServiceName)
        super.init()
        listener.delegate = self
    }

    func start() {
        queue.sync {
            // 上次异常退出可能把风扇留在手动模式
            if let driver = try? connectedDriver(), driver.isManual {
                log.notice("启动时发现风扇处于手动模式，恢复自动")
                driver.restore()
            }
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in self?.checkWatchdog() }
        timer.resume()
        watchdog = timer
        listener.resume()
    }

    // MARK: - XPC

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.setCodeSigningRequirement(FanHelperInfo.clientRequirement)
        connection.exportedInterface = NSXPCInterface(with: FanHelperProtocol.self)
        connection.exportedObject = self
        connection.invalidationHandler = { [weak self] in self?.clientDisconnected() }
        queue.sync { connections += 1 }
        connection.resume()
        return true
    }

    private func clientDisconnected() {
        queue.async {
            self.connections = max(0, self.connections - 1)
            if self.connections == 0 {
                self.log.notice("App 已断开，恢复自动")
                self.driver?.restore()
            }
        }
    }

    func version(reply: @escaping (Int) -> Void) {
        reply(FanHelperInfo.version)
    }

    func setSpeed(_ fraction: Double, reply: @escaping (String?) -> Void) {
        queue.async {
            self.lastCommand = Date()
            guard !self.shouldAbortSMC() else { return reply(nil) }
            do {
                try self.connectedDriver().set(fraction: fraction, shouldCancel: { [weak self] in
                    self?.shouldAbortSMC() ?? true
                })
                reply(nil)
            } catch {
                if self.shouldAbortSMC() {
                    reply(nil)
                    return
                }
                self.log.error("设置转速失败：\(String(describing: error), privacy: .public)")
                reply(String(describing: error))
            }
        }
    }

    func restoreAutomatic(reply: @escaping (String?) -> Void) {
        queue.async {
            self.lastCommand = Date()
            self.driver?.restore()
            reply(nil)
        }
    }

    func purgeMemory(reply: @escaping (String?) -> Void) {
        purgeQueue.async {
            let now = ProcessInfo.processInfo.systemUptime
            if self.lastPurgeAt > 0, now - self.lastPurgeAt < FanHelperInfo.purgeCooldown {
                reply("操作过于频繁，请稍后再试")
                return
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/purge")
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                process.waitUntilExit()
                self.lastPurgeAt = ProcessInfo.processInfo.systemUptime
                reply(process.terminationStatus == 0 ? nil : "purge 退出码 \(process.terminationStatus)")
            } catch {
                reply("无法运行 purge：\(error.localizedDescription)")
            }
        }
    }

    // MARK: - 兜底

    private func checkWatchdog() {
        guard let driver, driver.isManual,
              Date().timeIntervalSince(lastCommand) > FanHelperInfo.watchdogTimeout else { return }
        log.notice("长时间没有收到指令，恢复自动")
        driver.restore()
    }

    func willSleep() {
        stateLock.withLock { isSleeping = true }
        queue.sync { driver?.restore() }
    }

    func didWake() {
        stateLock.withLock { isSleeping = false }
    }

    func shutdown() {
        stateLock.withLock { isShuttingDown = true }
        queue.sync { driver?.restore() }
    }

    private func connectedDriver() throws -> FanDriver {
        if let driver { return driver }
        let created = try FanDriver()
        driver = created
        return created
    }
}

// MARK: - 睡眠 / 唤醒

private var powerPort: io_connect_t = 0
private var powerNotifier: io_object_t = 0

private func observePower(_ service: FanHelperService) {
    var notifyPort: IONotificationPortRef?
    let context = Unmanaged.passUnretained(service).toOpaque()
    powerPort = IORegisterForSystemPower(context, &notifyPort, { context, _, messageType, argument in
        guard let context else { return }
        let service = Unmanaged<FanHelperService>.fromOpaque(context).takeUnretainedValue()
        switch messageType {
        case 0xE000_0270: // kIOMessageCanSystemSleep：从不阻止睡眠
            IOAllowPowerChange(powerPort, Int(bitPattern: argument))
        case 0xE000_0280: // kIOMessageSystemWillSleep：先交还系统再允许睡眠
            service.willSleep()
            IOAllowPowerChange(powerPort, Int(bitPattern: argument))
        case 0xE000_0300: // kIOMessageSystemHasPoweredOn：等待硬件完全唤醒再恢复控制
            service.didWake()
        default:
            break
        }
    }, &powerNotifier)
    if let notifyPort {
        IONotificationPortSetDispatchQueue(notifyPort, .main)
    }
}

// MARK: - 入口

let service = FanHelperService(machServiceName: FanHelperInfo.label)
service.start()
observePower(service)

// launchd 卸载、关机时发 SIGTERM，先恢复自动再退出
signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
let signalSources = [SIGTERM, SIGINT].map { sig in
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler {
        service.shutdown()
        exit(0)
    }
    source.resume()
    return source
}

withExtendedLifetime(signalSources) { dispatchMain() }

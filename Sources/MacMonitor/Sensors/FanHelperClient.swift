import Foundation
#if canImport(MacMonitorShared)
import MacMonitorShared
#endif

/// 连接 root 助手的 XPC 客户端（风扇控制、内存清理共用一条连接）。回调可能在任意线程，调用方自己切回主线程。
@MainActor
final class FanHelperClient {
    var onDisconnect: (() -> Void)?
    private var connection: NSXPCConnection?

    func version(reply: @escaping (Int?) -> Void) {
        // 助手没在运行时 XPC 可能既不回复也不报错，自己加个超时并在超时后重置失效连接
        let once = Once(reply)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if once.call(nil) {
                self?.reset()
            }
        }
        proxy { _ in once.call(nil) }?.version { once.call($0) }
    }

    func setSpeed(_ fraction: Double, reply: @escaping (String?) -> Void) {
        proxy { reply("无法连接风扇助手：\($0.localizedDescription)") }?.setSpeed(fraction, reply: reply)
    }

    func restoreAutomatic(reply: @escaping (String?) -> Void) {
        proxy { reply($0.localizedDescription) }?.restoreAutomatic(reply: reply)
    }

    func purgeMemory(reply: @escaping (String?) -> Void) {
        proxy { reply("无法连接助手：\($0.localizedDescription)") }?.purgeMemory(reply: reply)
    }

    /// 断开连接（重新安装前调用），助手会因此恢复自动
    func reset() {
        connection?.invalidate()
        connection = nil
    }

    private func proxy(onError: @escaping (Error) -> Void) -> FanHelperProtocol? {
        let connection = connection ?? makeConnection()
        return connection.remoteObjectProxyWithErrorHandler(onError) as? FanHelperProtocol
    }

    private func makeConnection() -> NSXPCConnection {
        let options: NSXPCConnection.Options = FanHelperInfo.useUserDomain ? [] : .privileged
        let connection = NSXPCConnection(machServiceName: FanHelperInfo.label, options: options)
        connection.remoteObjectInterface = NSXPCInterface(with: FanHelperProtocol.self)
        let id = ObjectIdentifier(connection)
        let lost: @Sendable () -> Void = { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // reset() 之后可能已经建了新连接，只清理自己这条
                    guard let self, let current = self.connection, ObjectIdentifier(current) == id else { return }
                    current.invalidate()
                    self.connection = nil
                    self.onDisconnect?()
                }
            }
        }
        connection.invalidationHandler = lost
        connection.interruptionHandler = lost
        connection.resume()
        self.connection = connection
        return connection
    }
}

/// 保证回调只执行一次（超时和真实回复谁先到用谁）
private final class Once<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var callback: ((T) -> Void)?

    init(_ callback: @escaping (T) -> Void) { self.callback = callback }

    @discardableResult
    func call(_ value: T) -> Bool {
        lock.lock()
        let cb = callback
        callback = nil
        lock.unlock()
        guard let cb else { return false }
        cb(value)
        return true
    }
}

import Foundation
import Observation

/// 内存清理：通过 root 助手运行 purge，清空文件缓存（非活跃内存）。
///
/// macOS 本身会在需要时回收缓存，清理后打开过的文件再访问会变慢一点，
/// 所以这里只在用户点击时执行，不做定时自动清理。
@MainActor
@Observable
final class MemoryCleaner {
    private(set) var isCleaning = false
    /// 清理结果，几秒后自动清掉
    private(set) var result: String?

    @ObservationIgnored private let helper: FanControl
    @ObservationIgnored private let freeMemory: () async -> UInt64
    @ObservationIgnored private var resultTask: Task<Void, Never>?

    init(helper: FanControl, freeMemory: @escaping () async -> UInt64) {
        self.helper = helper
        self.freeMemory = freeMemory
    }

    var isReady: Bool { helper.isReady }

    func clean() {
        guard !isCleaning else { return }
        guard helper.isReady else {
            // 助手没装或版本过旧（旧版没有 purge 接口），走安装流程
            if helper.helperState != .unknown { helper.install() }
            return
        }
        isCleaning = true
        result = nil
        Task { [weak self] in
            guard let self else { return }
            let before = await self.freeMemory()
            let error: String? = await withCheckedContinuation { continuation in
                self.helper.client.purgeMemory { err in
                    continuation.resume(returning: err)
                }
            }
            self.isCleaning = false
            if let error {
                self.show("清理失败", detail: error)
            } else {
                let after = await self.freeMemory()
                let gained = after > before ? after - before : 0
                self.show(gained >= 50_000_000 ? "释放缓存 \(Format.memoryGB(gained))" : "缓存已释放")
            }
        }
    }

    private func show(_ text: String, detail: String? = nil) {
        result = text
        if let detail { NSLog("内存清理：%@", detail) }
        resultTask?.cancel()
        resultTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.result = nil
        }
    }
}

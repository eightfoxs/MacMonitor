import Foundation
#if canImport(MacMonitorShared)
import MacMonitorShared
#endif

/// 以 root 身份写 SMC 控制风扇（Apple Silicon）。
///
/// 写入顺序参考 FanBar / macos-smc-fan 的研究：
///   1. F{n}Md = 1 切到手动（M3 之后的机型要先写 Ftst = 1 解锁，等它生效）
///   2. F{n}Tg = 目标转速
///   恢复时 F{n}Md = 0、F{n}Tg = 0，有 Ftst 的再写回 0。
/// M1 Max 实测：F0Md / F1Md 存在，没有 Ftst，自动模式下 Md 读出来是 3。
final class FanDriver {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private struct Fan {
        let index: Int
        let min: Double
        let max: Double
    }

    private let smc: SMC
    private let fans: [Fan]
    private let hasForceTest: Bool
    /// 上次写入的目标转速，没变化就不重复写
    private var lastTargets: [Int: Double] = [:]

    init() throws {
        guard let smc = SMC() else { throw Failure(description: "无法连接 AppleSMC") }
        let count = Int(smc.double("FNum") ?? 0)
        guard (1...4).contains(count) else { throw Failure(description: "没有可控制的风扇") }
        guard smc.read("F0Md") != nil else { throw Failure(description: "此 Mac 不支持手动风扇模式（缺少 F0Md）") }
        fans = try (0..<count).map { i in
            guard let min = smc.double("F\(i)Mn"), let max = smc.double("F\(i)Mx"), min >= 0, max > min else {
                throw Failure(description: "风扇 \(i + 1) 的转速范围无效")
            }
            return Fan(index: i, min: min, max: max)
        }
        self.smc = smc
        hasForceTest = smc.read("Ftst") != nil
    }

    var isManual: Bool {
        if fans.contains(where: { smc.read("F\($0.index)Md")?.bytes.first == 1 }) {
            return true
        }
        return hasForceTest && smc.read("Ftst")?.bytes.first == 1
    }

    /// 所有风扇转到 最高转速 × fraction，并限制在硬件范围内
    func set(fraction: Double, shouldCancel: () -> Bool = { false }) throws {
        guard fraction.isFinite else { throw Failure(description: "无效的转速比例") }
        let fraction = Swift.min(Swift.max(fraction, 0), 1)
        do {
            for fan in fans {
                if shouldCancel() {
                    restore()
                    return
                }
                // 每次都检查模式：睡眠唤醒或系统干预后 SMC 可能自己切回自动
                if smc.read("F\(fan.index)Md")?.bytes.first != 1 {
                    try enableManual(fan.index, shouldCancel: shouldCancel)
                    lastTargets[fan.index] = nil
                }
                if shouldCancel() {
                    restore()
                    return
                }
                let target = (Swift.min(Swift.max(fan.max * fraction, fan.min), fan.max)).rounded()
                if lastTargets[fan.index] != target {
                    try smc.write("F\(fan.index)Tg", double: target)
                    lastTargets[fan.index] = target
                }
            }
        } catch {
            // 只改了一半的状态不安全，整体交还系统
            restore()
            throw error
        }
    }

    /// 交还系统自动控制。尽量每一步都执行，不因单个失败中断。
    func restore() {
        for fan in fans {
            try? smc.write("F\(fan.index)Md", bytes: [0])
            try? smc.write("F\(fan.index)Tg", double: 0)
        }
        if hasForceTest { try? smc.write("Ftst", bytes: [0]) }
        lastTargets = [:]
    }

    private func enableManual(_ index: Int, shouldCancel: () -> Bool) throws {
        let key = "F\(index)Md"
        if (try? smc.write(key, bytes: [1])) != nil { return }
        guard hasForceTest else { throw Failure(description: "无法切换风扇 \(index + 1) 到手动模式") }

        // 较新的机型需要先进入测试模式，SMC 要过一会儿才放开 Md 的写入
        try smc.write("Ftst", bytes: [1])
        let deadline = Date().addingTimeInterval(8)
        // 分段休眠，保证系统即将睡眠或 SIGTERM 时可在 100ms 内中止等待
        for _ in 0..<5 {
            if shouldCancel() { throw Failure(description: "操作已取消") }
            Thread.sleep(forTimeInterval: 0.1)
        }
        while Date() < deadline {
            if shouldCancel() { throw Failure(description: "操作已取消") }
            if (try? smc.write(key, bytes: [1])) != nil { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
        throw Failure(description: "风扇 \(index + 1) 解锁手动模式超时")
    }
}

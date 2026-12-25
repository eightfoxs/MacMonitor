import Foundation
#if canImport(MacMonitorShared)
import MacMonitorShared
#endif

struct FanReading {
    var rpm: Double
    var min: Double
    var max: Double

    /// 当前转速 / 最高转速。按 最低~最高 区间算的话，最低档运转会显示成 0%，不直观。
    var fraction: Double {
        guard rpm > 0, max > 0 else { return 0 }
        return Swift.min(rpm / max, 1)
    }
}

struct ThermalSample {
    var cpuTemp: Double?
    var gpuTemp: Double?
    var fans: [FanReading] = []
    var systemPower: Double?   // 整机功耗（W）
}

/// 温度、风扇、整机功耗，全部来自 SMC
final class ThermalSampler {
    // 动态枚举失败时的兜底候选键（覆盖 M1/M2/M3/M4 常见核心温度传感器）
    private static let cpuFallbackCandidates = [
        "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0T", "Tp0V", "Tp0X", "Tp0Y",
        "Tp0b", "Tp0e", "Tp0f", "Tp0h", "Tp0j", "Tp0l", "Tp0p", "Tp0t", "Tp0x",
        "Tp11", "Tp15", "Tp19", "Tp1h", "Tp1t",
        "Te05", "Te09", "Te0H", "Te0L", "Te0P", "Te0S",
    ]
    private static let gpuFallbackCandidates = [
        "Tg05", "Tg0D", "Tg0G", "Tg0H", "Tg0K", "Tg0L", "Tg0M", "Tg0N", "Tg0P", "Tg0Q",
        "Tg0R", "Tg0S", "Tg0T", "Tg0U", "Tg0V", "Tg0X", "Tg0a", "Tg0d", "Tg0f", "Tg0g", "Tg0j", "Tg0n",
    ]

    private let smc: SMC?
    private let cpuKeys: [String]
    private let gpuKeys: [String]
    private let fanCount: Int
    private let fanLimits: [(min: Double, max: Double)]

    init() {
        let smc = SMC()
        self.smc = smc
        if let smc {
            // 优先通过 SMC 枚举本机所有有效温度键，自动适配 M1/M2/M3/M4/M5+
            let enumerated = smc.allKeys()
            let discoveredCPU = enumerated.filter { key in
                (key.hasPrefix("Tp") || key.hasPrefix("Te")) && Self.isPlausibleTemp(smc.double(key))
            }
            let discoveredGPU = enumerated.filter { key in
                key.hasPrefix("Tg") && Self.isPlausibleTemp(smc.double(key))
            }
            cpuKeys = discoveredCPU.isEmpty
                ? Self.cpuFallbackCandidates.filter { Self.isPlausibleTemp(smc.double($0)) }
                : discoveredCPU
            gpuKeys = discoveredGPU.isEmpty
                ? Self.gpuFallbackCandidates.filter { Self.isPlausibleTemp(smc.double($0)) }
                : discoveredGPU
        } else {
            cpuKeys = []
            gpuKeys = []
        }
        let rawFans = Int(smc?.double("FNum") ?? 0)
        fanCount = min(max(rawFans, 0), 8)
        fanLimits = (0..<fanCount).map { i in
            (smc?.double("F\(i)Mn") ?? 0, smc?.double("F\(i)Mx") ?? 0)
        }
    }

    private static func isPlausibleTemp(_ value: Double?) -> Bool {
        guard let value else { return false }
        return value > 5 && value < 130
    }

    func sample() -> ThermalSample {
        guard let smc else { return ThermalSample() }
        let fans = fanLimits.enumerated().map { i, limit in
            FanReading(rpm: smc.double("F\(i)Ac") ?? 0, min: limit.min, max: limit.max)
        }
        return ThermalSample(
            cpuTemp: Self.average(cpuKeys.compactMap(smc.double)),
            gpuTemp: Self.average(gpuKeys.compactMap(smc.double)),
            fans: fans,
            systemPower: smc.double("PSTR")
        )
    }

    /// 过滤掉明显异常的读数（传感器未就绪时可能是 0 或很大的值）
    private static func average(_ values: [Double]) -> Double? {
        let valid = values.filter { $0 > 5 && $0 < 130 }
        return valid.isEmpty ? nil : valid.reduce(0, +) / Double(valid.count)
    }
}

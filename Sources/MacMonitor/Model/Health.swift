import Foundation

/// 健康度：从 100 分开始按各项负载扣分。规则是自定义的，可以按需调整。
struct Health {
    let score: Int
    let label: String
    let issue: String

    init(cpu: CPUSample, memory: MemorySample, disk: DiskSample, thermal: ThermalSample) {
        var score = 100.0
        var issues: [(weight: Double, text: String)] = []

        // 80°C 以上开始扣分，100°C 扣满 25 分
        let hottest = [thermal.cpuTemp, thermal.gpuTemp].compactMap { $0 }.max() ?? 0
        if hottest > 80 {
            let p = min((hottest - 80) * 1.25, 25)
            score -= p
            issues.append((p, thermal.cpuTemp == hottest ? "CPU 温度偏高" : "GPU 温度偏高"))
        }

        if cpu.total > 0.5 {
            let p = (cpu.total - 0.5) * 60       // 满载扣 30 分
            score -= p
            issues.append((p, "CPU 负载偏高"))
        }
        switch memory.pressure {
        case .warning: score -= 15; issues.append((15, "内存压力偏高"))
        case .critical: score -= 30; issues.append((30, "内存压力严重"))
        case .normal: break
        }
        let swapGB = Double(memory.swapUsed) / 1_073_741_824
        if swapGB > 2 {
            let p = min((swapGB - 2) * 2, 10)
            score -= p
            issues.append((p, "交换空间占用较多"))
        }
        if disk.total > 0 {
            let freeRatio = Double(disk.free) / Double(disk.total)
            if freeRatio < 0.1 {
                let p = (0.1 - freeRatio) * 200   // 剩余为 0 时扣 20 分
                score -= p
                issues.append((p, "磁盘空间不足"))
            }
        }

        self.score = max(0, min(100, Int(score.rounded())))
        switch self.score {
        case 90...: label = "优秀"
        case 75..<90: label = "良好"
        case 60..<75: label = "一般"
        default: label = "较差"
        }
        issue = issues.max { $0.weight < $1.weight }?.text ?? "系统运行平稳"
    }
}

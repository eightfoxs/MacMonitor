import Foundation

enum Format {
    static func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))" }

    /// 内存用 1024 进制（和活动监视器一致）
    static func memoryGB(_ bytes: UInt64) -> String {
        String(format: "%.2f GB", Double(bytes) / 1_073_741_824)
    }

    static func swapGB(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_073_741_824
        return gb < 0.05 ? "0 GB" : String(format: gb < 10 ? "%.1f GB" : "%.0f GB", gb)
    }

    /// 磁盘用 1000 进制（和访达一致）
    static func diskGB(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_000_000_000
        return gb >= 1000 ? String(format: "%.1f TB", gb / 1000) : String(format: "%.0f GB", gb)
    }

    /// 速率拆成数值和单位，方便大字号显示
    static func rateParts(_ bytesPerSec: Double) -> (value: String, unit: String) {
        let kb = bytesPerSec / 1024
        if kb < 1 { return ("0", "KB/s") }
        if kb < 1000 { return (String(format: "%.0f", kb), "KB/s") }
        let mb = kb / 1024
        if mb < 1000 { return (String(format: mb < 10 ? "%.1f" : "%.0f", mb), "MB/s") }
        return (String(format: "%.1f", mb / 1024), "GB/s")
    }

    static func rate(_ bytesPerSec: Double) -> String {
        if bytesPerSec > 0, bytesPerSec < 1024 { return "<1 KB/s" }
        let p = rateParts(bytesPerSec)
        return "\(p.value) \(p.unit)"
    }

    private static let bootDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()

    static func uptime(since boot: Date, now: Date = Date()) -> String {
        let s = max(0, Int(now.timeIntervalSince(boot)))
        let d = s / 86400, h = s % 86400 / 3600, m = s % 3600 / 60
        if d > 0 { return "\(d) 天 \(h) 小时" }
        if h > 0 { return "\(h) 小时 \(m) 分钟" }
        return "\(m) 分钟"
    }

    static func bootDate(_ date: Date) -> String {
        bootDateFormatter.string(from: date)
    }

    static func temp(_ v: Double?) -> String {
        v.map { "\(Int($0.rounded()))" } ?? "--"
    }

    static func watts(_ v: Double?) -> String? {
        guard let v else { return nil }
        return v < 10 ? String(format: "%.1fW", v) : String(format: "%.0fW", v)
    }

    /// 负载描述，有功耗时附在后面：「低负载 · 3.1W」
    static func load(_ v: Double, watts w: Double?) -> String {
        [loadLabel(v), watts(w)].compactMap { $0 }.joined(separator: " · ")
    }

    static func rpm(_ v: Double) -> String { "\(Int(v.rounded()))" }

    static func processMemory(_ bytes: UInt64) -> String {
        let mb = Double(bytes) / 1_048_576
        return mb >= 1024 ? String(format: "%.1f GB", mb / 1024) : String(format: "%.0f MB", mb)
    }

    static func loadLabel(_ v: Double) -> String {
        switch v {
        case ..<0.3: return "低负载"
        case ..<0.7: return "中负载"
        default: return "高负载"
        }
    }
}

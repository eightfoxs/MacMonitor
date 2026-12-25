import Darwin

enum MemoryPressure: Int {
    case normal = 1, warning = 2, critical = 4
}

struct MemorySample {
    var total: UInt64 = 0
    var used: UInt64 = 0
    var swapUsed: UInt64 = 0
    var pressure: MemoryPressure = .normal
    var free: UInt64 = 0
    var fileCache: UInt64 = 0

    var usage: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

/// 「已用」的算法和活动监视器一致：App 内存 + 联动 + 压缩
final class MemorySampler {
    private let host = mach_host_self()
    private let total: UInt64
    private let pageSize: UInt64

    init(total: UInt64) {
        self.total = total
        var size: vm_size_t = 0
        host_page_size(host, &size)
        pageSize = UInt64(size)
    }

    func sample() -> MemorySample {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return MemorySample(total: total) }

        // XNU 每核计数器无锁聚合时偶发 purgeable > internal，需防止无符号减法下溢崩溃
        let internalPages = UInt64(stats.internal_page_count)
        let purgeablePages = UInt64(stats.purgeable_count)
        let app = internalPages > purgeablePages ? internalPages - purgeablePages : 0
        let wired = UInt64(stats.wire_count)
        let compressed = UInt64(stats.compressor_page_count)
        let swap: xsw_usage? = Sysctl.value("vm.swapusage")
        let level: Int32 = Sysctl.value("kern.memorystatus_vm_pressure_level") ?? 1

        return MemorySample(
            total: total,
            used: (app + wired + compressed) * pageSize,
            swapUsed: swap?.xsu_used ?? 0,
            pressure: MemoryPressure(rawValue: Int(level)) ?? .normal,
            free: UInt64(stats.free_count) * pageSize,
            fileCache: UInt64(stats.external_page_count) * pageSize
        )
    }
}

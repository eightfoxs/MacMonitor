import Darwin

struct CPUSample {
    var total: Double = 0          // 0...1
    var cores: [Double] = []       // 每个核心 0...1
    var efficiencyCount: Int = 0   // Apple Silicon 上前 N 个是 E 核
    var pCores: Double = 0
    var eCores: Double = 0
}

/// 用 host_processor_info 的 tick 差值计算占用
final class CPUSampler {
    private struct CoreTicks {
        let user: UInt32
        let system: UInt32
        let nice: UInt32
        let idle: UInt32
    }

    private let host = mach_host_self()
    private var previous: [CoreTicks] = []
    private let efficiencyCount: Int

    init(efficiencyCount: Int) {
        self.efficiencyCount = efficiencyCount
    }

    func sample() -> CPUSample {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return CPUSample() }
        defer {
            vm_deallocate(mach_task_self_,
                          vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }

        var current: [CoreTicks] = []
        current.reserveCapacity(Int(count))
        for i in 0..<Int(count) {
            let base = i * Int(CPU_STATE_MAX)
            current.append(CoreTicks(
                user: UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                system: UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                nice: UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]),
                idle: UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            ))
        }
        defer { previous = current }
        guard previous.count == current.count else {
            return CPUSample(cores: Array(repeating: 0, count: current.count), efficiencyCount: efficiencyCount)
        }

        var cores: [Double] = []
        cores.reserveCapacity(current.count)
        var sumBusy: UInt64 = 0, sumTotal: UInt64 = 0
        for (now, old) in zip(current, previous) {
            // 逐项做 32 位回绕减法，避免内核 32 位 tick 溢出后在 UInt64 下产生巨额差值导致求和崩溃
            let dUser = UInt64(now.user &- old.user)
            let dSystem = UInt64(now.system &- old.system)
            let dNice = UInt64(now.nice &- old.nice)
            let dIdle = UInt64(now.idle &- old.idle)
            let busy = dUser + dSystem + dNice
            let total = busy + dIdle
            sumBusy += busy
            sumTotal += total
            cores.append(total > 0 ? Double(busy) / Double(total) : 0)
        }

        let e = min(efficiencyCount, cores.count)
        let eSlice = cores.prefix(e), pSlice = cores.dropFirst(e)
        return CPUSample(
            total: sumTotal > 0 ? Double(sumBusy) / Double(sumTotal) : 0,
            cores: cores,
            efficiencyCount: e,
            pCores: pSlice.isEmpty ? 0 : pSlice.reduce(0, +) / Double(pSlice.count),
            eCores: eSlice.isEmpty ? 0 : eSlice.reduce(0, +) / Double(eSlice.count)
        )
    }
}

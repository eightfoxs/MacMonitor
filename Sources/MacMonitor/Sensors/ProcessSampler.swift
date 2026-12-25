import Darwin
import Foundation

/// 同一个 App 的所有进程合并成一组
struct ProcessGroup: Identifiable {
    let id: pid_t              // 主进程 pid
    let name: String
    let bundlePath: String?    // .app 路径，用来取图标
    let executablePath: String?
    var memory: UInt64 = 0     // 字节（phys_footprint，和活动监视器的「内存」一致）
    var cpu: Double = 0        // 百分比，多核时可超过 100
    var power: Double = 0      // W
    var processCount = 0
    var isTerminable = false   // 采样期预判是否可被当前用户安全退出，避免 UI 渲染期调用系统调用
}

/// 遍历进程，用 proc_pid_rusage 的累计值做差得到 CPU 和功耗。
/// 不以 root 运行时，root 和其他用户的进程读不到，列表以当前用户的进程为主。
final class ProcessSampler {
    /// 动态加载私有符号 `responsibility_get_pid_responsible_for_pid`，避免未来 macOS 变动导致启动即崩
    private typealias ResponsiblePIDFunc = @convention(c) (pid_t) -> pid_t
    private static let responsiblePIDFunc: ResponsiblePIDFunc? = {
        // Darwin 上 RTLD_DEFAULT 等于 UnsafeMutableRawPointer(bitPattern: -2)
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }
        return unsafeBitCast(sym, to: ResponsiblePIDFunc.self)
    }()

    private static let protectedNames: Set<String> = ["loginwindow", "launchd", "WindowServer", "kernel_task"]

    private struct Previous {
        let start: UInt64
        let cpu: UInt64     // mach 时间单位
        let energy: UInt64  // nJ
    }

    private struct Identity {
        let startStamp: UInt64
        let name: String
        let bundle: String?
        let path: String?
        let isTerminable: Bool
    }

    private var previous: [pid_t: Previous] = [:]
    private var identityCache: [pid_t: Identity] = [:]
    private var lastTime: UInt64 = 0
    private let nanosPerTick: Double
    private let selfPID = getpid()
    private let selfUID = getuid()

    init() {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        nanosPerTick = Double(tb.numer) / Double(tb.denom)
    }

    /// 清掉上次的基准（窗口重新显示时调用）
    func reset() {
        previous = [:]
        lastTime = 0
    }

    func sample() -> [ProcessGroup] {
        let pids = Self.allPids()
        let now = mach_absolute_time()
        let elapsedNs = lastTime > 0 ? Double(now - lastTime) * nanosPerTick : 0
        lastTime = now

        var current: [pid_t: Previous] = [:]
        var groups: [pid_t: ProcessGroup] = [:]

        for pid in pids where pid > 0 {
            guard let usage = Self.usage(pid) else { continue }
            let cpu = usage.ri_user_time + usage.ri_system_time
            let entry = Previous(start: usage.ri_proc_start_abstime, cpu: cpu, energy: usage.ri_energy_nj)
            current[pid] = entry

            var cpuPercent = 0.0, watts = 0.0
            // 同一个 pid 且启动时间相同才算同一个进程，避免 pid 复用或计数器抖动造成跳变
            if elapsedNs > 0, let old = previous[pid], old.start == entry.start {
                if cpu >= old.cpu {
                    cpuPercent = Double(cpu - old.cpu) * nanosPerTick / elapsedNs * 100
                }
                if usage.ri_energy_nj >= old.energy {
                    watts = Double(usage.ri_energy_nj - old.energy) / elapsedNs
                }
            }

            var owner = Self.responsiblePID(for: pid)
            // 不把所有挂在 launchd (PID 1) 下的独立进程合并到一起
            if owner <= 1 { owner = pid }

            if groups[owner] == nil {
                let resolved = resolveIdentity(owner: owner, childPID: pid, childStart: entry.start)
                owner = resolved.effectiveOwner
                let identity = resolved.identity
                identityCache[owner] = identity
                if groups[owner] == nil {
                    groups[owner] = ProcessGroup(
                        id: owner,
                        name: identity.name,
                        bundlePath: identity.bundle,
                        executablePath: identity.path,
                        isTerminable: identity.isTerminable
                    )
                }
            }
            groups[owner]!.memory += usage.ri_phys_footprint
            groups[owner]!.cpu += cpuPercent
            groups[owner]!.power += watts
            groups[owner]!.processCount += 1
        }

        previous = current
        // 清理已退出进程的缓存
        let alive = Set(pids)
        identityCache = identityCache.filter { alive.contains($0.key) }
        return Array(groups.values)
    }

    private static func responsiblePID(for pid: pid_t) -> pid_t {
        responsiblePIDFunc?(pid) ?? pid
    }

    private func resolveIdentity(owner: pid_t, childPID: pid_t, childStart: UInt64) -> (effectiveOwner: pid_t, identity: Identity) {
        let bsd = Self.bsdInfo(for: owner)
        // 用 (启动时间戳) 校验 PID 复用；bsdInfo 不可读时退回到子进程启动时间
        let stamp: UInt64
        if let bsd {
            stamp = (bsd.pbi_start_tvsec << 20) ^ bsd.pbi_start_tvusec
        } else if owner == childPID {
            stamp = childStart
        } else {
            stamp = 0
        }

        if stamp != 0, let cached = identityCache[owner], cached.startStamp == stamp {
            return (owner, cached)
        }

        let ownerPath = Self.path(for: owner)
        let ownerProcName = ownerPath == nil ? Self.processName(owner) : nil

        // 若 owner 是不可读的外部/root 进程（路径和进程名都拿不到），不拿任意子进程冒充它，改按子进程独立显示
        if owner != childPID, ownerPath == nil, ownerProcName == nil {
            return resolveIdentity(owner: childPID, childPID: childPID, childStart: childStart)
        }

        let bundle = ownerPath.flatMap(Self.outermostApp)
        let name: String
        if let bundle {
            // 访达开了「显示所有文件扩展名」时 displayName 会带 .app，去掉
            let display = FileManager.default.displayName(atPath: bundle)
            name = display.hasSuffix(".app") ? String(display.dropLast(4)) : display
        } else if let ownerPath {
            name = (ownerPath as NSString).lastPathComponent
        } else {
            name = ownerProcName ?? "进程 \(owner)"
        }

        let canTerminate = owner > 1
            && owner != selfPID
            && !Self.protectedNames.contains(name)
            && bsd?.pbi_uid == selfUID

        return (owner, Identity(startStamp: stamp, name: name, bundle: bundle, path: ownerPath, isTerminable: canTerminate))
    }

    private static func bsdInfo(for pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    private static func path(for pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let len = proc_pidpath(pid, &buf, UInt32(buf.count))
        return len > 0 ? String(decoding: buf.prefix(Int(len)).map { UInt8(bitPattern: $0) }, as: UTF8.self) : nil
    }

    /// 取路径里最外层的 .app，例如 Chrome.app/Contents/Frameworks/.../Helper.app → Chrome.app
    static func outermostApp(in path: String) -> String? {
        if let range = path.range(of: ".app/") { return String(path[..<range.lowerBound]) + ".app" }
        return path.hasSuffix(".app") ? path : nil
    }

    private static func processName(_ pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: 256)
        let len = proc_name(pid, &buf, UInt32(buf.count))
        return len > 0 ? String(decoding: buf.prefix(Int(len)).map { UInt8(bitPattern: $0) }, as: UTF8.self) : nil
    }

    private static func usage(_ pid: pid_t) -> rusage_info_v6? {
        var info = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
            }
        }
        return result == 0 ? info : nil
    }

    private static func allPids() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return count > 0 ? Array(pids.prefix(Int(count))) : []
    }
}

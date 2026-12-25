import Darwin
import Foundation
import Network

struct NetworkSample {
    var downRate: Double = 0   // 字节/秒
    var upRate: Double = 0
    var kind: String = "未连接"
}

/// 网速：NET_RT_IFLIST2 的 64 位计数差值；连接类型：NWPathMonitor
final class NetworkSampler {
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var primary: (name: String, kind: String)?
    private var last: (rx: UInt64, tx: UInt64, name: String)?
    private var lastTime: TimeInterval?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            // 开了 TUN 代理时首选接口是 utun（类型 other），实际流量仍走物理网卡，所以优先选物理网卡
            let physical: Set<NWInterface.InterfaceType> = [.wifi, .wiredEthernet, .cellular]
            let iface = path.status == .satisfied
                ? (path.availableInterfaces.first { physical.contains($0.type) } ?? path.availableInterfaces.first)
                : nil
            let value = iface.map { ($0.name, Self.label(for: $0.type)) }
            self.lock.withLock { self.primary = value }
        }
        monitor.start(queue: DispatchQueue(label: "MacMonitor.network"))
    }

    deinit { monitor.cancel() }

    func sample() -> NetworkSample {
        let now = ProcessInfo.processInfo.systemUptime
        let iface = lock.withLock { primary }
        guard let iface else {
            last = nil
            lastTime = nil
            return NetworkSample()
        }

        let counters = Self.counters()
        let current = counters[iface.name] ?? (0, 0)
        var sample = NetworkSample(kind: iface.kind)
        // 换了网卡就重新建立基准，避免出现巨大的跳变
        if let last, last.name == iface.name, let t = lastTime {
            let dt = now - t
            if dt > 0, current.rx >= last.rx, current.tx >= last.tx {
                sample.downRate = Double(current.rx - last.rx) / dt
                sample.upRate = Double(current.tx - last.tx) / dt
            }
        }
        last = (current.rx, current.tx, iface.name)
        lastTime = now
        return sample
    }

    private static func label(for type: NWInterface.InterfaceType) -> String {
        switch type {
        case .wifi: return "Wi-Fi"
        case .wiredEthernet: return "有线"
        case .cellular: return "蜂窝"
        default: return "其他"
        }
    }

    private static func counters() -> [String: (rx: UInt64, tx: UInt64)] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var len = 0
        guard sysctl(&mib, 6, nil, &len, nil, 0) == 0, len > 0 else { return [:] }
        var buf = [UInt8](repeating: 0, count: len)
        guard sysctl(&mib, 6, &buf, &len, nil, 0) == 0 else { return [:] }

        var result: [String: (rx: UInt64, tx: UInt64)] = [:]
        buf.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= len {
                let hdr = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                let msgLen = Int(hdr.ifm_msglen)
                guard msgLen > 0 else { break }
                if Int32(hdr.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= len {
                    let hdr2 = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var nameBuf = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(hdr2.ifm_index), &nameBuf) != nil {
                        let name = String(decoding: nameBuf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                        result[name] = (hdr2.ifm_data.ifi_ibytes, hdr2.ifm_data.ifi_obytes)
                    }
                }
                offset += msgLen
            }
        }
        return result
    }
}

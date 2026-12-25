import Foundation
import IOKit

struct DiskSample {
    var total: Int64 = 0
    var free: Int64 = 0
    var readRate: Double = 0    // 字节/秒
    var writeRate: Double = 0

    var usedFraction: Double { total > 0 ? 1 - Double(free) / Double(total) : 0 }
}

/// 空间来自启动卷；读写速度按每个 IOBlockStorageDriver 分别求差再累加，避免热插拔外置盘导致计数回退跳变
final class DiskSampler {
    private var lastByDrive: [UInt64: (read: UInt64, write: UInt64)]?
    private var lastTime: TimeInterval?
    private var cachedSpace: (total: Int64, free: Int64) = (0, 0)
    private var spaceCheckedAt: TimeInterval = -.infinity

    func sample() -> DiskSample {
        let now = ProcessInfo.processInfo.systemUptime
        // 可用空间变化慢，30 秒查一次
        if now - spaceCheckedAt > 30 {
            let url = URL(fileURLWithPath: "/")
            if let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]) {
                cachedSpace = (Int64(v.volumeTotalCapacity ?? 0), v.volumeAvailableCapacityForImportantUsage ?? 0)
            }
            spaceCheckedAt = now
        }

        var sample = DiskSample(total: cachedSpace.total, free: cachedSpace.free)
        let current = Self.ioBytesByDrive()
        if let last = lastByDrive, let t = lastTime {
            let dt = now - t
            if dt > 0 {
                var readDelta: UInt64 = 0, writeDelta: UInt64 = 0
                for (id, cur) in current {
                    guard let prev = last[id] else { continue }
                    if cur.read >= prev.read { readDelta += cur.read - prev.read }
                    if cur.write >= prev.write { writeDelta += cur.write - prev.write }
                }
                sample.readRate = Double(readDelta) / dt
                sample.writeRate = Double(writeDelta) / dt
            }
        }
        lastByDrive = current
        lastTime = now
        return sample
    }

    private static func ioBytesByDrive() -> [UInt64: (read: UInt64, write: UInt64)] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else {
            return [:]
        }
        defer { IOObjectRelease(iterator) }

        var result: [UInt64: (read: UInt64, write: UInt64)] = [:]
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            var entryID: UInt64 = 0
            if IORegistryEntryGetRegistryEntryID(entry, &entryID) == KERN_SUCCESS,
               let stats = IORegistryEntryCreateCFProperty(entry, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any] {
                let read = (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                let write = (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
                result[entryID] = (read, write)
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
        }
        return result
    }
}

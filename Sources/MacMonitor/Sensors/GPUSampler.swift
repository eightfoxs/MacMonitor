import Foundation
import IOKit

struct GPUSample {
    var usage: Double?   // 0...1，读不到时为 nil
}

/// 从 IOAccelerator 的 PerformanceStatistics 读取 GPU 占用
final class GPUSampler {
    let coreCount: Int?

    init() {
        coreCount = Self.firstAccelerator { entry in
            (IORegistryEntryCreateCFProperty(entry, "gpu-core-count" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? NSNumber)?.intValue
        }
    }

    func sample() -> GPUSample {
        let usage: Int? = Self.firstAccelerator { entry in
            guard let stats = IORegistryEntryCreateCFProperty(entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any] else { return nil }
            return (stats["Device Utilization %"] as? NSNumber)?.intValue
        }
        return GPUSample(usage: usage.map { min(Double($0), 100) / 100 })
    }

    private static func firstAccelerator<T>(_ read: (io_registry_entry_t) -> T?) -> T? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            defer { IOObjectRelease(entry) }
            if let value = read(entry) { return value }
            entry = IOIteratorNext(iterator)
        }
        return nil
    }
}

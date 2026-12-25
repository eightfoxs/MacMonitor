import Darwin
import Foundation

/// sysctl 的轻量封装
enum Sysctl {
    static func value<T>(_ name: String) -> T? {
        var size = MemoryLayout<T>.size
        let ptr = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<T>.alignment)
        defer { ptr.deallocate() }
        guard sysctlbyname(name, ptr, &size, nil, 0) == 0 else { return nil }
        return ptr.load(as: T.self)
    }

    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

/// 静态的机器信息，启动时读取一次
struct SystemInfo {
    let chip: String
    let memoryBytes: UInt64
    let osVersion: String
    let coreCount: Int
    let efficiencyCores: Int
    let bootDate: Date

    static func load() -> SystemInfo {
        let brand = Sysctl.string("machdep.cpu.brand_string") ?? "Mac"
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let os = v.patchVersion > 0
            ? "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
            : "macOS \(v.majorVersion).\(v.minorVersion)"
        let boot: timeval? = Sysctl.value("kern.boottime")
        return SystemInfo(
            chip: brand.replacingOccurrences(of: "Apple ", with: ""),
            memoryBytes: Sysctl.value("hw.memsize") ?? 0,
            osVersion: os,
            coreCount: Int(Sysctl.value("hw.ncpu") as Int32? ?? 0),
            efficiencyCores: Int(Sysctl.value("hw.perflevel1.logicalcpu") as Int32? ?? 0),
            bootDate: boot.map { Date(timeIntervalSince1970: TimeInterval($0.tv_sec)) } ?? Date()
        )
    }
}

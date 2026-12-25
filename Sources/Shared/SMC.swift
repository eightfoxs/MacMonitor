import Foundation
import IOKit

/// AppleSMC 访问。读取任何进程都可以，写入（风扇控制）只有 root 才会成功。
/// 结构体布局必须和内核的 SMCKeyData_t 一致（80 字节）。
/// 参考 exelban/stats、SMCKit 的实现。App 和风扇助手进程共用这个文件。
public final class SMC {
    public struct Value {
        public var type: UInt32
        public var bytes: [UInt8]
    }

    public struct Failure: Error, CustomStringConvertible {
        public let key: String
        public let code: Int32
        public var description: String { "SMC \(key) 失败（\(code)）" }
    }

    private var connection: io_connect_t = 0
    private var keyInfoCache: [UInt32: SMCKeyInfo] = [:]
    private let lock = NSLock()

    /// 内核 `SMCKeyData_t` 固定为 80 字节，暴露给单元测试做 ABI 布局断言
    public static var keyDataSize: Int { MemoryLayout<SMCKeyData>.size }

    public init?() {
        precondition(MemoryLayout<SMCKeyData>.size == 80, "SMCKeyData must be 80 bytes")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return nil }
    }

    deinit { IOServiceClose(connection) }

    /// 枚举当前机型所有 SMC key（通过 `#KEY` 数量 + `cmdReadIndex` 逐项读取）
    public func allKeys() -> [String] {
        guard let countVal = read("#KEY"), countVal.bytes.count == 4 else { return [] }
        let rawCount = countVal.bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let count = Int(min(rawCount, 4096))
        var keys: [String] = []
        keys.reserveCapacity(count)
        for index in 0..<count {
            var input = SMCKeyData()
            input.data8 = Self.cmdReadIndex
            input.data32 = UInt32(index)
            if case .success(let output) = call(&input), output.key != 0 {
                keys.append(Self.keyString(output.key))
            }
        }
        return keys
    }

    /// 读取 flt（Apple Silicon）、fpe2（Intel 风扇）、sp78（温度）或 ui8 类型的数值
    public func double(_ key: String) -> Double? {
        guard let value = read(key) else { return nil }
        let bytes = value.bytes
        switch value.type {
        case Self.fourCC("flt ") where bytes.count == 4:
            return Double(bytes.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
        case Self.fourCC("fpe2") where bytes.count == 2:
            return Double(UInt16(bytes[0]) << 6 | UInt16(bytes[1]) >> 2)
        case Self.fourCC("sp78") where bytes.count == 2:
            let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(raw) / 256.0
        case Self.fourCC("ui8 ") where bytes.count == 1:
            return Double(bytes[0])
        default:
            return nil
        }
    }

    public func read(_ key: String) -> Value? {
        let code = Self.fourCC(key)
        guard let info = keyInfo(code) else { return nil }
        var input = SMCKeyData()
        input.key = code
        input.keyInfo.dataSize = info.dataSize
        input.data8 = Self.cmdReadBytes
        guard case .success(let output) = call(&input) else { return nil }
        let all = withUnsafeBytes(of: output.bytes) { Array($0) }
        return Value(type: info.dataType, bytes: Array(all.prefix(Int(min(info.dataSize, 32)))))
    }

    /// 写入原始字节，长度按 key 的实际大小截断 / 补零
    public func write(_ key: String, bytes: [UInt8]) throws {
        let code = Self.fourCC(key)
        guard let info = keyInfo(code) else { throw Failure(key: key, code: -1) }
        var input = SMCKeyData()
        input.key = code
        input.keyInfo.dataSize = info.dataSize
        input.data8 = Self.cmdWriteBytes
        withUnsafeMutableBytes(of: &input.bytes) { buffer in
            for (i, byte) in bytes.prefix(Int(min(info.dataSize, 32))).enumerated() { buffer[i] = byte }
        }
        if case .failure(let code) = call(&input) { throw Failure(key: key, code: code) }
    }

    /// 按 key 的类型（flt / fpe2）编码后写入
    public func write(_ key: String, double value: Double) throws {
        guard value.isFinite, (0...16_000).contains(value), let info = keyInfo(Self.fourCC(key)) else {
            throw Failure(key: key, code: -2)
        }
        switch (info.dataType, info.dataSize) {
        case (Self.fourCC("flt "), 4):
            try write(key, bytes: withUnsafeBytes(of: Float(value)) { Array($0) })
        case (Self.fourCC("fpe2"), 2):
            let raw = UInt16(value * 4)
            try write(key, bytes: [UInt8(raw >> 8), UInt8(raw & 0xff)])
        default:
            throw Failure(key: key, code: -3)
        }
    }

    private func keyInfo(_ code: UInt32) -> SMCKeyInfo? {
        if let cached = lock.withLock({ keyInfoCache[code] }) { return cached }
        var input = SMCKeyData()
        input.key = code
        input.data8 = Self.cmdReadKeyInfo
        guard case .success(let output) = call(&input) else { return nil }
        lock.withLock { keyInfoCache[code] = output.keyInfo }
        return output.keyInfo
    }

    private enum CallResult {
        case success(SMCKeyData)
        case failure(Int32)
    }

    private func call(_ input: inout SMCKeyData) -> CallResult {
        lock.withLock {
            var output = SMCKeyData()
            var size = MemoryLayout<SMCKeyData>.size
            let result = IOConnectCallStructMethod(connection, Self.kernelIndex, &input, size, &output, &size)
            if result != kIOReturnSuccess { return .failure(result) }
            // SMC 自己的错误码（如 0x84 无权限、0x85 未找到）
            return output.result == 0 ? .success(output) : .failure(Int32(output.result))
        }
    }

    private static let kernelIndex: UInt32 = 2
    private static let cmdReadBytes: UInt8 = 5
    private static let cmdWriteBytes: UInt8 = 6
    private static let cmdReadIndex: UInt8 = 8
    private static let cmdReadKeyInfo: UInt8 = 9

    public static func fourCC(_ s: String) -> UInt32 {
        let bytes = Array(s.utf8.prefix(4))
        var result: UInt32 = 0
        for i in 0..<4 {
            let b: UInt8 = i < bytes.count ? bytes[i] : 0x20
            result = (result << 8) | UInt32(b)
        }
        return result
    }

    public static func keyString(_ code: UInt32) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF),
        ]
        return String(decoding: bytes, as: UTF8.self)
    }
}

private struct SMCVersion {
    var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0
    var release: UInt16 = 0
}

private struct SMCPLimitData {
    var version: UInt16 = 0, length: UInt16 = 0
    var cpuPLimit: UInt32 = 0, gpuPLimit: UInt32 = 0, memPLimit: UInt32 = 0
}

private struct SMCKeyInfo {
    var dataSize: UInt32 = 0
    var dataType: UInt32 = 0
    var attributes: UInt8 = 0
    // C 里这个结构体按 4 字节对齐，大小是 12，Swift 需要手动补齐
    var padding: (UInt8, UInt8, UInt8) = (0, 0, 0)
}

private struct SMCKeyData {
    var key: UInt32 = 0
    var version = SMCVersion()
    var pLimitData = SMCPLimitData()
    var keyInfo = SMCKeyInfo()
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
        = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
}

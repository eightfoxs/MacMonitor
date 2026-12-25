import Foundation

struct PowerSample {
    var cpu: Double?   // W
    var gpu: Double?
}

/// CPU / GPU 功耗：IOReport 的 Energy Model 组，两次采样的能量差 / 时间。
/// libIOReport 没有公开头文件，用 dlsym 加载。参考 macmon 的实现。
final class PowerSampler {
    private typealias CopyChannelsInGroup = @convention(c) (CFString, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
    private typealias CreateSubscription = @convention(c) (UnsafeRawPointer?, CFMutableDictionary,
                                                           UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>,
                                                           UInt64, CFTypeRef?) -> Unmanaged<AnyObject>?
    private typealias CreateSamples = @convention(c) (AnyObject, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias CreateSamplesDelta = @convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias GetString = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias GetInteger = @convention(c) (CFDictionary, Int32) -> Int64

    private let lib: UnsafeMutableRawPointer
    private let createSamples: CreateSamples
    private let createDelta: CreateSamplesDelta
    private let channelName: GetString
    private let unitLabel: GetString
    private let integerValue: GetInteger
    private let subscription: AnyObject
    private let channels: CFMutableDictionary

    private var last: (sample: CFDictionary, time: TimeInterval)?

    init?() {
        guard let lib = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW) else { return nil }
        var initialized = false
        defer { if !initialized { dlclose(lib) } }

        guard let copyGroup: CopyChannelsInGroup = Self.symbol(lib, "IOReportCopyChannelsInGroup"),
              let subscribe: CreateSubscription = Self.symbol(lib, "IOReportCreateSubscription"),
              let createSamples: CreateSamples = Self.symbol(lib, "IOReportCreateSamples"),
              let createDelta: CreateSamplesDelta = Self.symbol(lib, "IOReportCreateSamplesDelta"),
              let channelName: GetString = Self.symbol(lib, "IOReportChannelGetChannelName"),
              let unitLabel: GetString = Self.symbol(lib, "IOReportChannelGetUnitLabel"),
              let integerValue: GetInteger = Self.symbol(lib, "IOReportSimpleGetIntegerValue"),
              let group = copyGroup("Energy Model" as CFString, nil, 0, 0, 0)?.takeRetainedValue()
        else { return nil }

        var subscribed: Unmanaged<CFMutableDictionary>?
        guard let sub = subscribe(nil, group, &subscribed, 0, nil)?.takeRetainedValue(),
              let channels = subscribed?.takeRetainedValue()
        else { return nil }

        self.lib = lib
        self.createSamples = createSamples
        self.createDelta = createDelta
        self.channelName = channelName
        self.unitLabel = unitLabel
        self.integerValue = integerValue
        self.subscription = sub
        self.channels = channels
        initialized = true
    }

    deinit {
        dlclose(lib)
    }

    func sample() -> PowerSample {
        guard let current = createSamples(subscription, channels, nil)?.takeRetainedValue() else { return PowerSample() }
        let now = ProcessInfo.processInfo.systemUptime
        defer { last = (current, now) }
        guard let last,
              let delta = createDelta(last.sample, current, nil)?.takeRetainedValue() as NSDictionary?,
              let items = delta["IOReportChannels"] as? [NSDictionary]
        else { return PowerSample() }

        let dt = now - last.time
        guard dt > 0 else { return PowerSample() }

        var cpu: Double?, gpu: Double?
        for item in items {
            let dict = item as CFDictionary
            guard let name = channelName(dict)?.takeUnretainedValue() as String? else { continue }
            // 只取汇总通道，避免和 GPU0、PACC0_CPU 这类分项重复计算
            guard name == "CPU Energy" || name == "GPU Energy" else { continue }
            let raw = integerValue(dict, 0)
            guard raw >= 0 else { continue }
            let unit = unitLabel(dict)?.takeUnretainedValue() as String? ?? "mJ"
            guard let scale = Self.joules(per: unit) else { continue }
            let watts = Double(raw) * scale / dt
            if name == "CPU Energy" { cpu = watts } else { gpu = watts }
        }
        return PowerSample(cpu: cpu, gpu: gpu)
    }

    static func joules(per unit: String) -> Double? {
        switch unit.trimmingCharacters(in: .whitespaces) {
        case "nJ": 1e-9
        case "uJ", "\u{00B5}J", "\u{03BC}J": 1e-6  // 兼容 MICRO SIGN (µ) 与希腊字母 mu (μ)
        case "mJ": 1e-3
        case "J": 1
        default: nil
        }
    }

    private static func symbol<T>(_ lib: UnsafeMutableRawPointer, _ name: String) -> T? {
        dlsym(lib, name).map { unsafeBitCast($0, to: T.self) }
    }
}

import Foundation
import Observation

/// 后台采样器返回的一帧完整快照
private struct MetricsSnapshot: Sendable {
    let cpu: CPUSample
    let memory: MemorySample
    let disk: DiskSample
    let network: NetworkSample
    let gpu: GPUSample
    let thermal: ThermalSample
    let power: PowerSample
    let processes: [ProcessGroup]?
}

/// 所有底层 IOKit / Mach / proc 采集均在后台串行队列执行，避免阻塞主线程导致 UI 掉帧
private final class MetricsCollector: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.macmonitor.collector", qos: .utility)
    private let cpuSampler: CPUSampler
    private let memorySampler: MemorySampler
    private let diskSampler = DiskSampler()
    private let networkSampler = NetworkSampler()
    private let gpuSampler = GPUSampler()
    private let thermalSampler = ThermalSampler()
    private let powerSampler = PowerSampler()
    private let processSampler = ProcessSampler()

    let gpuCores: Int?

    init(info: SystemInfo) {
        cpuSampler = CPUSampler(efficiencyCount: info.efficiencyCores)
        memorySampler = MemorySampler(total: info.memoryBytes)
        gpuCores = gpuSampler.coreCount
    }

    func primeBaseline(includeProcesses: Bool) async -> MetricsSnapshot {
        await withCheckedContinuation { continuation in
            queue.async {
                // 先采一次建立差值基准（CPU / 网速 / 磁盘 / 功耗都要靠差值）
                _ = self.cpuSampler.sample()
                _ = self.diskSampler.sample()
                _ = self.networkSampler.sample()
                _ = self.powerSampler?.sample()
                if includeProcesses {
                    _ = self.processSampler.sample()
                }
                continuation.resume(returning: self.collectLocked(includeProcesses: includeProcesses))
            }
        }
    }

    func sample(includeProcesses: Bool) async -> MetricsSnapshot {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.collectLocked(includeProcesses: includeProcesses))
            }
        }
    }

    /// 窗口重新可见时重建基准，同时立即返回最新进程列表（名称/内存/PID 立即呈现，CPU 下一轮出差值）
    func resetAndSampleProcesses() async -> [ProcessGroup] {
        await withCheckedContinuation { continuation in
            queue.async {
                self.processSampler.reset()
                continuation.resume(returning: self.processSampler.sample())
            }
        }
    }

    func sampleFreeMemory() async -> UInt64 {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.memorySampler.sample().free)
            }
        }
    }

    private func collectLocked(includeProcesses: Bool) -> MetricsSnapshot {
        MetricsSnapshot(
            cpu: cpuSampler.sample(),
            memory: memorySampler.sample(),
            disk: diskSampler.sample(),
            network: networkSampler.sample(),
            gpu: gpuSampler.sample(),
            thermal: thermalSampler.sample(),
            power: powerSampler?.sample() ?? PowerSample(),
            processes: includeProcesses ? processSampler.sample() : nil
        )
    }
}

/// 统一调度各采集器，保存最近的历史数据
@MainActor
@Observable
final class MetricsStore {
    /// 够 1 秒间隔存 10 分钟
    static let historyLimit = 600

    let info = SystemInfo.load()
    let gpuCores: Int?
    let fanControl: FanControl
    let memoryCleaner: MemoryCleaner

    var cpu = CPUSample()
    var memory = MemorySample()
    var disk = DiskSample()
    var network = NetworkSample()
    var gpu = GPUSample()
    var thermal = ThermalSample()
    var power = PowerSample()
    var processes: [ProcessGroup] = []

    var cpuHistory: [Double] = []
    var cpuTempHistory: [(time: TimeInterval, value: Double)] = []
    var gpuTempHistory: [(time: TimeInterval, value: Double)] = []
    var gpuHistory: [Double] = []
    var memoryHistory: [Double] = []
    var downHistory: [Double] = []
    var upHistory: [Double] = []

    /// 主窗口可见时才采集进程列表，这是最耗资源的一项
    var dashboardVisible = false {
        didSet {
            guard dashboardVisible, !oldValue, task != nil else { return }
            let collector = self.collector
            Task { [weak self] in
                let groups = await collector.resetAndSampleProcesses()
                guard let self, self.dashboardVisible else { return }
                self.processes = groups
            }
        }
    }

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let collector: MetricsCollector
    @ObservationIgnored private var task: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
        fanControl = FanControl(settings: settings)
        let collector = MetricsCollector(info: info)
        self.collector = collector
        memoryCleaner = MemoryCleaner(helper: fanControl) { await collector.sampleFreeMemory() }
        gpuCores = collector.gpuCores
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            guard let self else { return }
            let first = await self.collector.primeBaseline(includeProcesses: self.dashboardVisible)
            guard !Task.isCancelled else { return }
            self.apply(first)

            while !Task.isCancelled {
                // 每轮重新读间隔，设置里改了立即生效
                let seconds = self.settings.refreshInterval
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                let snapshot = await self.collector.sample(includeProcesses: self.dashboardVisible)
                guard !Task.isCancelled else { return }
                self.apply(snapshot)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func apply(_ snapshot: MetricsSnapshot) {
        cpu = snapshot.cpu
        memory = snapshot.memory
        disk = snapshot.disk
        network = snapshot.network
        gpu = snapshot.gpu
        thermal = snapshot.thermal
        fanControl.update(thermal: thermal)
        power = snapshot.power
        if let processes = snapshot.processes { self.processes = processes }

        let now = ProcessInfo.processInfo.systemUptime
        Self.append(cpu.total, to: &cpuHistory)
        if let t = thermal.cpuTemp { Self.append((now, t), to: &cpuTempHistory) }
        if let t = thermal.gpuTemp { Self.append((now, t), to: &gpuTempHistory) }
        Self.append(gpu.usage ?? 0, to: &gpuHistory)
        Self.append(memory.usage, to: &memoryHistory)
        Self.append(network.downRate, to: &downHistory)
        Self.append(network.upRate, to: &upHistory)
    }

    /// 最近 5 分钟的 CPU / GPU 最高温度（基于单调时间戳，切换刷新间隔不失真）
    var peakTemp5m: Double? {
        let cutoff = ProcessInfo.processInfo.systemUptime - 300
        let cpuPeak = cpuTempHistory.lazy.filter { $0.time >= cutoff }.map(\.value).max()
        let gpuPeak = gpuTempHistory.lazy.filter { $0.time >= cutoff }.map(\.value).max()
        return [cpuPeak, gpuPeak].compactMap { $0 }.max()
    }

    var health: Health {
        Health(cpu: cpu, memory: memory, disk: disk, thermal: thermal)
    }

    private static func append<T>(_ value: T, to history: inout [T]) {
        history.append(value)
        if history.count > historyLimit { history.removeFirst(history.count - historyLimit) }
    }
}

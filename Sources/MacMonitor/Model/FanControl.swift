import Foundation
import Observation
#if canImport(MacMonitorShared)
import MacMonitorShared
#endif

enum FanMode: String, CaseIterable, Identifiable {
    case auto, balanced, strong, full, fixed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "自动"
        case .balanced: "均衡"
        case .strong: "强劲"
        case .full: "全速"
        case .fixed: "自定义"
        }
    }

    var detail: String {
        switch self {
        case .auto: "由系统自动调节"
        case .balanced: "60°C 起逐步提速，95°C 全速"
        case .strong: "50°C 起提速，85°C 全速"
        case .full: "所有风扇保持最高转速"
        case .fixed: "保持固定转速"
        }
    }

    /// 温度 → 转速比例（相对最高转速）。低于第一个点时交还系统自动控制，
    /// 这样低温时仍能停转静音，曲线只负责「比系统更积极」。
    var curve: [(temp: Double, fraction: Double)]? {
        switch self {
        case .balanced: [(60, 0.30), (70, 0.45), (80, 0.65), (88, 0.85), (95, 1)]
        case .strong: [(50, 0.40), (60, 0.55), (70, 0.75), (78, 0.90), (85, 1)]
        default: nil
        }
    }
}

/// 风扇控制：根据模式和温度算出目标转速，通过 XPC 交给 root 助手写入 SMC。
@MainActor
@Observable
final class FanControl {
    enum HelperState: Equatable {
        case unknown
        case notInstalled
        case outdated
        case notResponding
        case ready
    }

    static let fixedRange: ClosedRange<Double> = 30...100

    private(set) var helperState: HelperState = .unknown
    private(set) var isInstalling = false
    /// 当前下发的转速比例，nil 表示系统自动
    private(set) var target: Double?
    private(set) var lastError: String?

    var mode: FanMode {
        get { settings.fanMode }
        set {
            settings.fanMode = newValue
            lastError = nil
            apply()
        }
    }

    var fixedPercent: Double {
        get { settings.fanFixedPercent }
        set {
            settings.fanFixedPercent = min(max(newValue, Self.fixedRange.lowerBound), Self.fixedRange.upperBound)
            scheduleDebouncedApply()
        }
    }

    var isReady: Bool { helperState == .ready }

    @ObservationIgnored private let settings: AppSettings
    /// 内存清理也通过这条连接
    @ObservationIgnored let client = FanHelperClient()
    /// 平滑后的温度：升温立即响应，降温缓慢回落，避免风扇忽快忽慢
    @ObservationIgnored private var smoothedTemp: Double?
    @ObservationIgnored private var missedTempTicks = 0
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var fixedApplyTask: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
        client.onDisconnect = { [weak self] in
            Task { @MainActor in self?.helperLost() }
        }
    }

    /// 每个采样周期调用一次
    func update(thermal: ThermalSample) {
        let hottest = [thermal.cpuTemp, thermal.gpuTemp].compactMap { $0 }.max()
        if let hottest {
            missedTempTicks = 0
            smoothedTemp = smoothedTemp.map { hottest > $0 ? hottest : $0 * 0.8 + hottest * 0.2 } ?? hottest
        } else {
            // 容忍偶发 1~2 次 SMC 读空，避免风扇瞬间跌回自动再拉高
            missedTempTicks += 1
            if missedTempTicks >= 3 { smoothedTemp = nil }
        }
        if helperState == .unknown { refreshHelperState() }
        apply()
    }

    private func scheduleDebouncedApply() {
        fixedApplyTask?.cancel()
        fixedApplyTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            self?.apply()
        }
    }

    private func apply() {
        guard isReady else { return }
        let desired = desiredFraction()
        if let desired {
            target = desired
            client.setSpeed(desired) { [weak self] error in
                Task { @MainActor in self?.lastError = error }
            }
        } else if target != nil {
            client.restoreAutomatic { [weak self] error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        self.lastError = error
                    } else {
                        self.target = nil
                        self.lastError = nil
                    }
                }
            }
        }
    }

    private func desiredFraction() -> Double? {
        switch mode {
        case .auto: return nil
        case .full: return 1
        case .fixed: return fixedPercent / 100
        case .balanced, .strong:
            guard let curve = mode.curve, let temp = smoothedTemp else { return nil }
            // 已经接管时多留 3°C 回差，避免在第一个点附近反复切换
            let threshold = curve[0].temp - (target != nil ? 3 : 0)
            guard temp >= threshold else { return nil }
            return Self.interpolate(curve, at: temp)
        }
    }

    static func interpolate(_ curve: [(temp: Double, fraction: Double)], at temp: Double) -> Double {
        guard let first = curve.first, let last = curve.last else { return 0 }
        if temp <= first.temp { return first.fraction }
        if temp >= last.temp { return last.fraction }
        for (a, b) in zip(curve, curve.dropFirst()) where temp <= b.temp {
            return a.fraction + (b.fraction - a.fraction) * (temp - a.temp) / (b.temp - a.temp)
        }
        return last.fraction
    }

    /// 退出 App 时交还系统（助手发现连接断开也会自己恢复，这里是双保险）
    func shutdown() {
        guard target != nil else { return }
        let done = DispatchSemaphore(value: 0)
        client.restoreAutomatic { _ in done.signal() }
        _ = done.wait(timeout: .now() + 1)
    }

    // MARK: - 助手状态

    func refreshHelperState() {
        guard !isChecking else { return }
        guard FanHelperInstaller.isInstalled || FanHelperInfo.useUserDomain else {
            helperState = .notInstalled
            return
        }
        isChecking = true
        client.version { [weak self] version in
            Task { @MainActor in
                guard let self else { return }
                self.isChecking = false
                switch version {
                case nil: self.helperState = .notResponding
                case FanHelperInfo.version?: self.helperState = .ready
                default: self.helperState = .outdated
                }
                self.target = nil
                self.apply()
            }
        }
    }

    private func helperLost() {
        target = nil
        if helperState == .ready { helperState = .unknown }
    }

    func retryConnection() {
        client.reset()
        lastError = nil
        helperState = .unknown
        refreshHelperState()
    }

    func install() {
        run { try await FanHelperInstaller.install() }
    }

    func uninstall() {
        run { try await FanHelperInstaller.uninstall() }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        guard !isInstalling else { return }
        isInstalling = true
        lastError = nil
        client.reset()
        target = nil
        Task {
            do {
                try await action()
            } catch is FanHelperInstaller.Cancelled {
                // 用户在密码框点了取消
            } catch {
                lastError = "\(error)"
            }
            // launchd 拉起助手需要一点时间
            try? await Task.sleep(for: .seconds(1))
            isInstalling = false
            refreshHelperState()
        }
    }
}

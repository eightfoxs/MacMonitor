import AppKit
import Foundation
import Observation
import ServiceManagement
import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon.stars"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum CardKind: String, CaseIterable, Identifiable {
    case health, cpu, gpu, memory, temperature, disk, network, fan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .health: "健康度"
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "内存"
        case .temperature: "温度"
        case .disk: "可用空间"
        case .network: "网络"
        case .fan: "风扇"
        }
    }

    var icon: String {
        switch self {
        case .health: "sun.max"
        case .cpu: "cpu"
        case .gpu: "square.stack.3d.up"
        case .memory: "memorychip"
        case .temperature: "thermometer.medium"
        case .disk: "internaldrive"
        case .network: "globe"
        case .fan: "fan"
        }
    }

    /// 健康度、温度内容多，占 1.5 倍宽
    var weight: CGFloat { self == .health || self == .temperature ? 1.5 : 1 }
}

enum MenuBarItem: String, CaseIterable, Identifiable {
    case cpu, cpuTemp, gpu, memory, network

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: "CPU 占用"
        case .cpuTemp: "CPU 温度"
        case .gpu: "GPU 占用"
        case .memory: "内存占用"
        case .network: "下载速度"
        }
    }
}

/// 用户设置，修改后立即写入 UserDefaults
@MainActor
@Observable
final class AppSettings {
    static let defaultOrder = CardKind.allCases
    static let intervals: [Double] = [1, 2, 3, 5]

    var refreshInterval: Double {
        didSet { defaults.set(refreshInterval, forKey: Keys.interval) }
    }
    var cardOrder: [CardKind] {
        didSet { defaults.set(cardOrder.map(\.rawValue), forKey: Keys.cardOrder) }
    }
    var hiddenCards: Set<CardKind> {
        didSet { defaults.set(hiddenCards.map(\.rawValue), forKey: Keys.hiddenCards) }
    }
    var menuBarItems: Set<MenuBarItem> {
        didSet { defaults.set(menuBarItems.map(\.rawValue), forKey: Keys.menuBarItems) }
    }
    var showWindowOnLaunch: Bool {
        didSet { defaults.set(showWindowOnLaunch, forKey: Keys.showWindowOnLaunch) }
    }
    var fanMode: FanMode {
        didSet { defaults.set(fanMode.rawValue, forKey: Keys.fanMode) }
    }
    var fanFixedPercent: Double {
        didSet { defaults.set(fanFixedPercent, forKey: Keys.fanFixedPercent) }
    }
    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    var visibleCards: [CardKind] { cardOrder.filter { !hiddenCards.contains($0) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let interval = defaults.double(forKey: Keys.interval)
        refreshInterval = Self.intervals.contains(interval) ? interval : 2

        // 读取保存的顺序，以后新增的卡片追加到末尾
        var order = (defaults.stringArray(forKey: Keys.cardOrder) ?? []).compactMap(CardKind.init(rawValue:))
        order += Self.defaultOrder.filter { !order.contains($0) }
        cardOrder = order
        hiddenCards = Set((defaults.stringArray(forKey: Keys.hiddenCards) ?? []).compactMap(CardKind.init(rawValue:)))

        if let saved = defaults.stringArray(forKey: Keys.menuBarItems) {
            menuBarItems = Set(saved.compactMap(MenuBarItem.init(rawValue:)))
        } else {
            menuBarItems = [.cpu, .cpuTemp]
        }
        showWindowOnLaunch = defaults.object(forKey: Keys.showWindowOnLaunch) as? Bool ?? true
        fanMode = defaults.string(forKey: Keys.fanMode).flatMap(FanMode.init(rawValue:)) ?? .auto
        let percent = defaults.double(forKey: Keys.fanFixedPercent)
        fanFixedPercent = FanControl.fixedRange.contains(percent) ? percent : 60
        appearance = defaults.string(forKey: Keys.appearance).flatMap(AppAppearance.init(rawValue:)) ?? .system
    }

    func resetCards() {
        cardOrder = Self.defaultOrder
        hiddenCards = []
    }

    private enum Keys {
        static let interval = "refreshInterval"
        static let cardOrder = "cardOrder"
        static let hiddenCards = "hiddenCards"
        static let menuBarItems = "menuBarItems"
        static let showWindowOnLaunch = "showWindowOnLaunch"
        static let fanMode = "fanMode"
        static let fanFixedPercent = "fanFixedPercent"
        static let appearance = "appearance"
    }
}

/// 菜单栏上显示的文字
@MainActor
enum MenuBarText {
    static func make(store: MetricsStore, settings: AppSettings) -> String {
        MenuBarItem.allCases.filter(settings.menuBarItems.contains).compactMap { item -> String? in
            switch item {
            case .cpu: "CPU \(padded(store.cpu.total))%"
            case .cpuTemp: store.thermal.cpuTemp.map { "\(Format.temp($0))°C" }
            case .gpu: store.gpu.usage.map { "GPU \(padded($0))%" }
            case .memory: "内存 \(padded(store.memory.usage))%"
            case .network: "↓ \(Format.rate(store.network.downRate))"
            }
        }.joined(separator: "  ")
    }

    /// 个位数前面补一个数字宽度的空格，避免菜单栏宽度来回跳
    private static func padded(_ v: Double) -> String {
        let s = Format.percent(v)
        return s.count == 1 ? "\u{2007}" + s : s
    }
}

/// 开机自启（SMAppService，macOS 13+）
enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }
    static var isEnabled: Bool { status == .enabled }
    static var needsApproval: Bool { status == .requiresApproval }

    static func set(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

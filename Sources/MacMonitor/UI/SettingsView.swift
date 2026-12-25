import AppKit
import SwiftUI

struct SettingsView: View {
    static let size = CGSize(width: 500, height: 520)

    enum Tab: String, CaseIterable, Identifiable {
        case general, cards, menuBar, fan

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: "通用"
            case .cards: "卡片"
            case .menuBar: "菜单栏"
            case .fan: "风扇"
            }
        }

        var icon: String {
            switch self {
            case .general: "gearshape"
            case .cards: "square.grid.2x2"
            case .menuBar: "menubar.rectangle"
            case .fan: "fan"
            }
        }
    }

    let settings: AppSettings
    let store: MetricsStore

    @State private var selectedTab: Tab = .general

    var body: some View {
        VStack(spacing: 0) {
            // 透明标题栏区域，标题居中与主窗口风格统一
            Text("MacMonitor 设置")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(height: 36)

            // 自定义暖金分段标签栏（避免原生 TabView 出现系统蓝选中态）
            tabBar
                .padding(.horizontal, 18)
                .padding(.top, 2)
                .padding(.bottom, 14)

            Divider().overlay(Theme.cardStroke)

            Group {
                switch selectedTab {
                case .general: GeneralSettings(settings: settings)
                case .cards: CardSettings(settings: settings)
                case .menuBar: MenuBarSettings(settings: settings, store: store)
                case .fan: FanSettings(control: store.fanControl)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(WindowBackground(opacity: 0.94))
        .preferredColorScheme(settings.appearance.colorScheme)
        .tint(Theme.gold)
    }

    private var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(Tab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                        Text(tab.title)
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 7)
                                .fill(Theme.gold.gradient)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.cardStroke))
        .animation(.easeOut(duration: 0.16), value: selectedTab)
    }
}

// MARK: - 通用

private struct GeneralSettings: View {
    @Bindable var settings: AppSettings
    @State private var loginEnabled = LoginItem.isEnabled
    @State private var loginNeedsApproval = LoginItem.needsApproval
    @State private var loginError: String?

    private func refreshLoginState() {
        loginEnabled = LoginItem.isEnabled
        loginNeedsApproval = LoginItem.needsApproval
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SettingsSection(footer: "「跟随系统」会自动响应 macOS 日夜外观切换；浅色与深色均保留暖色调玻璃材质。") {
                    SettingsRow("外观") {
                        HStack(spacing: 2) {
                            ForEach(AppAppearance.allCases) { mode in
                                let active = settings.appearance == mode
                                Button {
                                    settings.appearance = mode
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: mode.icon)
                                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                        Text(mode.title)
                                            .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                    }
                                    .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                                    .padding(.horizontal, 10)
                                    .frame(height: 24)
                                    .background {
                                        if active {
                                            RoundedRectangle(cornerRadius: 6).fill(Theme.gold.gradient)
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.cardStroke))
                        .animation(.easeOut(duration: 0.15), value: settings.appearance)
                    }
                }

                SettingsSection(footer: "关闭「启动时显示主窗口」后，开机自启时只在菜单栏显示。") {
                    SettingsRow("刷新间隔") {
                        HStack(spacing: 2) {
                            ForEach(AppSettings.intervals, id: \.self) { seconds in
                                let active = settings.refreshInterval == seconds
                                Button {
                                    settings.refreshInterval = seconds
                                } label: {
                                    Text("\(Int(seconds)) 秒")
                                        .font(.system(size: 11.5, weight: active ? .semibold : .medium).monospacedDigit())
                                        .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                                        .frame(width: 46, height: 24)
                                        .background {
                                            if active {
                                                RoundedRectangle(cornerRadius: 6).fill(Theme.gold.gradient)
                                            }
                                        }
                                        .contentShape(RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.cardStroke))
                        .animation(.easeOut(duration: 0.15), value: settings.refreshInterval)
                    }
                    SettingsDivider()
                    SettingsRow("启动时显示主窗口") {
                        Toggle("", isOn: $settings.showWindowOnLaunch)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .labelsHidden()
                    }
                }

                SettingsSection(footer: "建议先把 MacMonitor 放进「应用程序」文件夹再开启，移动位置后需要重新开启。") {
                    SettingsRow("开机时自动启动") {
                        Toggle("", isOn: Binding(
                            get: { loginEnabled },
                            set: { newValue in
                                do {
                                    try LoginItem.set(newValue)
                                    loginError = nil
                                } catch {
                                    loginError = "设置失败：\(error.localizedDescription)"
                                }
                                refreshLoginState()
                            }
                        ))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                    }
                    if loginNeedsApproval {
                        SettingsDivider()
                        Text("需要在「系统设置 › 通用 › 登录项」中允许 MacMonitor。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.amber)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    if let loginError {
                        SettingsDivider()
                        Text(loginError)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.coral)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                }

                SettingsSection {
                    SettingsRow("版本") {
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                            .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .padding(18)
        }
        .scrollIndicators(.never)
        .onAppear { refreshLoginState() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLoginState()
        }
    }
}

// MARK: - 卡片

private struct CardSettings: View {
    @Bindable var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("拖动调整主窗口卡片顺序，关闭开关可隐藏对应卡片。")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)

            List {
                ForEach(settings.cardOrder) { kind in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                        Image(systemName: kind.icon)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Theme.gold)
                            .frame(width: 20)
                        Text(kind.title)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Toggle("", isOn: visibility(kind))
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .labelsHidden()
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(Theme.cardStroke)
                }
                .onMove { settings.cardOrder.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .padding(.vertical, 4)
            .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.cardStroke))

            HStack {
                Text("已显示 \(settings.visibleCards.count) / \(CardKind.allCases.count)")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Button("恢复默认") { settings.resetCards() }
                    .buttonStyle(SettingsButtonStyle())
            }
        }
        .padding(18)
    }

    private func visibility(_ kind: CardKind) -> Binding<Bool> {
        Binding(
            get: { !settings.hiddenCards.contains(kind) },
            set: { visible in
                if visible { settings.hiddenCards.remove(kind) } else { settings.hiddenCards.insert(kind) }
            }
        )
    }
}

// MARK: - 菜单栏

private struct MenuBarSettings: View {
    @Bindable var settings: AppSettings
    let store: MetricsStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SettingsSection(title: "菜单栏显示") {
                    ForEach(Array(MenuBarItem.allCases.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { SettingsDivider() }
                        SettingsRow(item.title) {
                            Toggle("", isOn: Binding(
                                get: { settings.menuBarItems.contains(item) },
                                set: { on in
                                    if on { settings.menuBarItems.insert(item) } else { settings.menuBarItems.remove(item) }
                                }
                            ))
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .labelsHidden()
                        }
                    }
                }

                SettingsSection(footer: "全部关闭时菜单栏只显示图标。点击图标可以打开小面板。") {
                    SettingsRow("预览") {
                        let text = MenuBarText.make(store: store, settings: settings)
                        HStack(spacing: 6) {
                            Image(systemName: "gauge.with.dots.needle.67percent")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Theme.gold)
                            Text(text.isEmpty ? "只显示图标" : text)
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.controlFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.cardStroke))
                    }
                }
            }
            .padding(18)
        }
        .scrollIndicators(.never)
    }
}

// MARK: - 风扇

private struct FanSettings: View {
    @Bindable var control: FanControl

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SettingsSection(footer: "控制风扇转速、清理内存需要 root 权限，助手装在 /Library/PrivilegedHelperTools，只接受 MacMonitor 的指令。App 退出、崩溃、30 秒无响应或电脑睡眠时，风扇会自动交还系统控制。") {
                    SettingsRow("系统助手") {
                        HStack(spacing: 6) {
                            Circle().fill(statusColor).frame(width: 7, height: 7)
                            Text(statusText)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    SettingsDivider()
                    HStack(spacing: 8) {
                        Button(control.helperState == .notInstalled ? "安装…" : "重新安装…", action: control.install)
                            .buttonStyle(SettingsButtonStyle(prominent: control.helperState != .ready))
                        if control.helperState == .notResponding {
                            Button("重新检测", action: control.retryConnection)
                                .buttonStyle(SettingsButtonStyle())
                        }
                        if control.helperState != .notInstalled {
                            Button("卸载…", action: control.uninstall)
                                .buttonStyle(SettingsButtonStyle(destructive: true))
                        }
                        Spacer()
                        if control.isInstalling { ProgressView().controlSize(.small) }
                    }
                    .disabled(control.isInstalling)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    if let error = control.lastError {
                        SettingsDivider()
                        Text(error)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.coral)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                }

                SettingsSection(footerView: {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(FanMode.allCases) { mode in
                            Text("\(mode.title)：\(mode.detail)")
                        }
                        Text("曲线按 CPU / GPU 中较高的温度计算，低于起点时由系统控制（可以停转静音）。")
                    }
                }) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("控制模式")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 2) {
                            ForEach(FanMode.allCases) { mode in
                                let active = control.mode == mode
                                Button {
                                    control.mode = mode
                                } label: {
                                    Text(mode.title)
                                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 24)
                                        .background {
                                            if active {
                                                RoundedRectangle(cornerRadius: 6).fill(Theme.teal.gradient)
                                            }
                                        }
                                        .contentShape(RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.cardStroke))
                        .animation(.easeOut(duration: 0.15), value: control.mode)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)

                    if control.mode == .fixed {
                        SettingsDivider()
                        SettingsRow("固定转速") {
                            HStack(spacing: 10) {
                                Slider(value: $control.fixedPercent, in: FanControl.fixedRange, step: 5)
                                    .frame(width: 180)
                                    .tint(Theme.teal)
                                Text("\(Int(control.fixedPercent))%")
                                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(width: 36, alignment: .trailing)
                            }
                        }
                    }
                }
                .disabled(!control.isReady)
                .opacity(control.isReady ? 1 : 0.52)
            }
            .padding(18)
        }
        .scrollIndicators(.never)
    }

    private var statusText: String {
        switch control.helperState {
        case .unknown: "检测中"
        case .notInstalled: "未安装"
        case .outdated: "版本过旧，请重新安装"
        case .notResponding: "已安装但没有响应"
        case .ready: "运行中"
        }
    }

    private var statusColor: Color {
        switch control.helperState {
        case .ready: Theme.green
        case .unknown: Theme.textTertiary
        default: Theme.amber
        }
    }
}

// MARK: - 设置页基础组件

private struct SettingsSection<Content: View, Footer: View>: View {
    var title: String?
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    init(title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) where Footer == AnyView {
        self.title = title
        self.content = content()
        self.footer = footer.map { AnyView(Text($0)) } ?? AnyView(EmptyView())
    }

    init(title: String? = nil, @ViewBuilder footerView: () -> Footer, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
        self.footer = footerView()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 6)
            }
            VStack(spacing: 0) {
                content
            }
            .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.cardStroke))

            footer
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .lineSpacing(2)
                .padding(.horizontal, 6)
        }
    }
}

private struct SettingsRow<Control: View>: View {
    let title: String
    @ViewBuilder var control: Control

    init(_ title: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 8)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .overlay(Theme.cardStroke)
            .padding(.leading, 14)
    }
}

private struct SettingsButtonStyle: ButtonStyle {
    var prominent = false
    var destructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(background, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                if !prominent {
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(destructive ? Theme.coral.opacity(0.28) : Theme.cardStroke)
                }
            }
            .opacity(configuration.isPressed ? 0.72 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 7))
    }

    private var foreground: Color {
        if prominent { return Theme.onAccent }
        if destructive { return Theme.coral }
        return Theme.textPrimary
    }

    private var background: AnyShapeStyle {
        if prominent { return AnyShapeStyle(Theme.gold.gradient) }
        if destructive { return AnyShapeStyle(Theme.coral.opacity(0.14)) }
        return AnyShapeStyle(Theme.controlFill)
    }
}

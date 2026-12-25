import AppKit
import Observation
import SwiftUI

/// 用 AppKit 管理生命周期：菜单栏常驻、窗口关闭后不退出、
/// 有窗口时显示 Dock 图标，没有窗口时只留菜单栏。界面仍然是 SwiftUI。
@main
enum MacMonitorMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let settings = AppSettings()
    private(set) lazy var store = MetricsStore(settings: settings)
    private(set) var statusItem: StatusItemController?
    private var dashboardWindow: NSWindow?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        observeAppearance()
        let willShowDashboard = settings.showWindowOnLaunch || DebugSnapshot.isRequested
        if willShowDashboard {
            store.dashboardVisible = true
        }
        store.start()
        statusItem = StatusItemController(
            store: store, settings: settings,
            onOpenDashboard: { [weak self] in self?.showDashboard() },
            onOpenSettings: { [weak self] in self?.showSettings() }
        )
        if willShowDashboard { showDashboard() }
        DebugSnapshot.scheduleIfRequested(app: self)
    }

    private func observeAppearance() {
        withObservationTracking {
            applyAppearance(settings.appearance)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeAppearance() }
        }
    }

    private func applyAppearance(_ appearance: AppAppearance) {
        let ns = appearance.nsAppearance
        NSApp.appearance = ns
        dashboardWindow?.appearance = ns
        settingsWindow?.appearance = ns
        statusItem?.updateAppearance(appearance)
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.fanControl.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// 点 Dock 图标、或在访达里再次打开 App 时显示主窗口
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showDashboard()
        return false
    }

    // MARK: - 窗口

    @objc func showDashboard() {
        let window = dashboardWindow ?? makeDashboardWindow()
        dashboardWindow = window
        if window.isMiniaturized { window.deminiaturize(nil) }
        updateActivationPolicy()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        store.dashboardVisible = true
    }

    @objc func showSettings() {
        let window = settingsWindow ?? makeSettingsWindow()
        settingsWindow = window
        updateActivationPolicy()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func makeDashboardWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1320, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "MacMonitor"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = settings.appearance.nsAppearance
        window.minSize = NSSize(width: 1100, height: 720)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: DashboardView(store: store, settings: settings))
        host.sizingOptions = [.minSize]
        window.contentView = host
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("MacMonitorDashboard")
        return window
    }

    private func makeSettingsWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: SettingsView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "MacMonitor 设置"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = settings.appearance.nsAppearance
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: SettingsView(settings: settings, store: store))
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(SettingsView.size)
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        // 关闭时释放窗口，SwiftUI 视图不再随数据刷新
        if window === dashboardWindow {
            dashboardWindow = nil
            store.dashboardVisible = false
        } else if window === settingsWindow {
            settingsWindow = nil
        }
        updateActivationPolicy()
    }

    /// 被其他窗口完全挡住、最小化、切到别的桌面时暂停进程采样
    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === dashboardWindow else { return }
        store.dashboardVisible = window.occlusionState.contains(.visible)
    }

    private func updateActivationPolicy() {
        let policy: NSApplication.ActivationPolicy = dashboardWindow != nil || settingsWindow != nil ? .regular : .accessory
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
    }

    // MARK: - 主菜单（有窗口时显示在屏幕顶部）

    private func buildMainMenu() {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 MacMonitor", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 MacMonitor", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 MacMonitor", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu: appMenu, title: "MacMonitor")

        // 搜索框需要 编辑 菜单才能用 ⌘C / ⌘V / ⌘A
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(submenu: editMenu, title: "编辑")

        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "主窗口", action: #selector(showDashboard), keyEquivalent: "0")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu: windowMenu, title: "窗口")
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }
}

private extension NSMenu {
    func addItem(submenu: NSMenu, title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
    }
}

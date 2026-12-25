import AppKit
import Observation
import SwiftUI

/// 菜单栏图标 + 点击弹出的小面板
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let store: MetricsStore
    private let settings: AppSettings
    private let onOpenDashboard: () -> Void
    private let onOpenSettings: () -> Void
    private var outsideClickMonitor: Any?

    init(store: MetricsStore, settings: AppSettings,
         onOpenDashboard: @escaping () -> Void, onOpenSettings: @escaping () -> Void) {
        self.store = store
        self.settings = settings
        self.onOpenDashboard = onOpenDashboard
        self.onOpenSettings = onOpenSettings
        super.init()

        if let button = item.button {
            let image = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "MacMonitor")
            image?.isTemplate = true
            button.image = image
            // 等宽数字，数值变化时菜单栏宽度不跳
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.target = self
            button.action = #selector(toggle(_:))
        }
        popover.behavior = .transient
        popover.appearance = settings.appearance.nsAppearance
        popover.delegate = self
        observeTitle()
    }

    func updateAppearance(_ appearance: AppAppearance) {
        popover.appearance = appearance.nsAppearance
    }

    var title: String { item.button?.title ?? "" }

    // MARK: - 菜单栏文字

    /// 读到的 store / settings 属性变化时自动刷新
    private func observeTitle() {
        withObservationTracking {
            updateTitle()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeTitle() }
        }
    }

    private func updateTitle() {
        guard let button = item.button else { return }
        let text = MenuBarText.make(store: store, settings: settings)
        // 文字没变就不赋值，菜单栏重绘也有开销
        guard button.title != text || button.image == nil else { return }
        button.title = text
        button.imagePosition = text.isEmpty ? .imageOnly : .imageLeading
    }

    // MARK: - 弹出面板

    @objc private func toggle(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            show(from: sender)
        }
    }

    private func show(from button: NSStatusBarButton) {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        // 每次打开时创建，关闭后释放，面板不显示时不占资源
        let panel = MenuBarPanel(
            store: store,
            appearance: settings.appearance,
            onOpenDashboard: { [weak self] in self?.closeThen { self?.onOpenDashboard() } },
            onOpenSettings: { [weak self] in self?.closeThen { self?.onOpenSettings() } },
            onQuit: { NSApp.terminate(nil) }
        )
        let controller = NSHostingController(rootView: panel)
        controller.sizingOptions = .preferredContentSize
        popover.appearance = settings.appearance.nsAppearance
        popover.contentViewController = controller
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)

        // App 不在前台时 transient 不一定能检测到外部点击，补一个全局监听
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.popover.performClose(nil) }
        }
    }

    private func closeThen(_ action: @escaping () -> Void) {
        popover.performClose(nil)
        action()
    }

    func popoverDidClose(_ notification: Notification) {
        if let monitor = outsideClickMonitor { NSEvent.removeMonitor(monitor) }
        outsideClickMonitor = nil
        popover.contentViewController = nil
    }
}

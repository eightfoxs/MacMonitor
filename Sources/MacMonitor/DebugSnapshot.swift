import AppKit
import SwiftUI

/// 调试用（仅 DEBUG 构建启用）：设置环境变量 MACMONITOR_SNAPSHOT=/path/to.png 后，启动 8 秒输出
///   - /path/to.png         主窗口
///   - /path/to-panel.png   菜单栏弹出面板
///   - /path/to-status.txt  菜单栏文字
/// 离屏渲染不需要屏幕录制权限。毛玻璃层无法离屏渲染，图里只显示渐变底色。
@MainActor
enum DebugSnapshot {
    #if DEBUG
    private(set) static var isRendering = false

    static var isRequested: Bool { path != nil }
    private static var path: String? { ProcessInfo.processInfo.environment["MACMONITOR_SNAPSHOT"] }

    static func scheduleIfRequested(app: AppDelegate) {
        guard let path else { return }
        Task {
            try? await Task.sleep(for: .seconds(8))
            isRendering = true
            defer { isRendering = false }

            let base = (path as NSString).deletingPathExtension
            let scheme: ColorScheme = ProcessInfo.processInfo.environment["MACMONITOR_SNAPSHOT_SCHEME"] == "light" ? .light : .dark
            render(DashboardView(store: app.store, settings: app.settings).frame(width: 1320, height: 860), scheme: scheme, to: path)
            render(MenuBarPanel(store: app.store, appearance: app.settings.appearance), scheme: scheme, to: base + "-panel.png")
            render(SettingsView(settings: app.settings, store: app.store), scheme: scheme, to: base + "-settings.png")
            // 顺便打开设置窗口，确认能正常创建
            app.showSettings()
            let settingsSize = NSApp.windows.first { $0.title == "MacMonitor 设置" }.map { "\(Int($0.frame.width))x\(Int($0.frame.height))" } ?? "未打开"
            let report = "status=\(app.statusItem?.title ?? "")\nsettings=\(settingsSize)\npolicy=\(NSApp.activationPolicy().rawValue)\n"
            try? report.write(toFile: base + "-status.txt", atomically: true, encoding: .utf8)
        }
    }

    private static func render(_ view: some View, scheme: ColorScheme, to path: String) {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
    #else
    static let isRendering = false
    static let isRequested = false
    static func scheduleIfRequested(app: AppDelegate) {}
    #endif
}

import AppKit
import Darwin

/// 结束进程，交互和活动监视器一致：弹窗确认，可选「退出」或「强制退出」。
///
/// 只允许结束当前用户自己的进程。root / 其他用户的进程本来就没权限，
/// 另外屏蔽几个结束后会注销或卡死桌面的进程，以及 MacMonitor 自己。
@MainActor
enum ProcessTerminator {
    private static let protectedNames: Set<String> = ["loginwindow", "launchd", "WindowServer", "kernel_task"]

    static func canTerminate(_ p: ProcessGroup) -> Bool {
        guard p.id > 1, p.id != getpid(), !protectedNames.contains(p.name) else { return false }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(p.id, PROC_PIDTBSDINFO, 0, &info, size) == size else { return false }
        return info.pbi_uid == getuid()
    }

    static func confirmAndTerminate(_ p: ProcessGroup) {
        guard canTerminate(p) else { return }
        let app = NSRunningApplication(processIdentifier: p.id)

        let alert = NSAlert()
        alert.messageText = "确定要退出「\(p.name)」吗？"
        var info = app != nil
            ? "「退出」会让 App 正常关闭，有未保存的内容时它会自己提示。「强制退出」会立即结束，未保存的内容会丢失。"
            : "「退出」会请求进程结束，「强制退出」会立即结束它。"
        if p.processCount > 1 { info += "\n它的 \(p.processCount - 1) 个子进程通常会随之退出。" }
        alert.informativeText = info
        alert.addButton(withTitle: "退出")
        let force = alert.addButton(withTitle: "强制退出")
        force.hasDestructiveAction = true
        alert.addButton(withTitle: "取消")

        let handle: (NSApplication.ModalResponse) -> Void = { response in
            switch response {
            case .alertFirstButtonReturn: terminate(p.id, app: app, force: false)
            case .alertSecondButtonReturn: terminate(p.id, app: app, force: true)
            default: break
            }
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(alert.runModal())
        }
    }

    private static func terminate(_ pid: pid_t, app: NSRunningApplication?, force: Bool) {
        // GUI App 走 NSRunningApplication，和 ⌘Q / 强制退出窗口的行为一致
        if let app, !app.isTerminated {
            if force { app.forceTerminate() } else { app.terminate() }
        } else {
            kill(pid, force ? SIGKILL : SIGTERM)
        }
    }
}

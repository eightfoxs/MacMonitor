import SwiftUI

/// 风扇模式切换 + 自定义转速滑杆；助手没装时显示安装按钮。卡片和菜单栏面板共用。
struct FanControlStrip: View {
    @Bindable var control: FanControl
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if control.isReady {
                ModeSelector(selection: $control.mode, compact: compact)
                if control.mode == .fixed {
                    HStack(spacing: 8) {
                        Slider(value: $control.fixedPercent, in: FanControl.fixedRange, step: 5)
                            .controlSize(.mini)
                        Text("\(Int(control.fixedPercent))%")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 34, alignment: .trailing)
                    }
                }
            } else {
                HelperPrompt(control: control)
            }
        }
    }
}

private struct ModeSelector: View {
    @Binding var selection: FanMode
    let compact: Bool

    var body: some View {
        HStack(spacing: 2) {
            ForEach(FanMode.allCases) { mode in
                Button { selection = mode } label: {
                    Text(mode.title)
                        .font(.system(size: compact ? 11 : 11.5, weight: selection == mode ? .semibold : .medium))
                        .foregroundStyle(selection == mode ? Theme.onAccent : Theme.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .background {
                            if selection == mode {
                                RoundedRectangle(cornerRadius: 5).fill(Theme.teal.gradient)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(mode.detail)
            }
        }
        .padding(2)
        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 7))
        .animation(.easeOut(duration: 0.15), value: selection)
    }
}

private struct HelperPrompt: View {
    let control: FanControl

    var body: some View {
        HStack(spacing: 8) {
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let action = actionTitle {
                Button(action: control.install) {
                    Text(control.isInstalling ? "安装中…" : action)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Theme.teal.gradient, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .disabled(control.isInstalling)
                .help("需要管理员密码，安装后才能手动控制风扇")
            }
        }
        .frame(height: 26)
    }

    private var message: String {
        switch control.helperState {
        case .unknown: "正在连接助手…"
        case .notInstalled: "手动控制需要安装系统助手"
        case .outdated: "助手需要更新"
        case .notResponding: "助手没有响应"
        case .ready: ""
        }
    }

    private var actionTitle: String? {
        switch control.helperState {
        case .unknown, .ready: nil
        case .notInstalled: "启用"
        case .outdated: "更新"
        case .notResponding: "重新安装"
        }
    }
}

import AppKit
import SwiftUI

/// 点击菜单栏图标弹出的小面板
struct MenuBarPanel: View {
    let store: MetricsStore
    var appearance: AppAppearance = .system
    var onOpenDashboard: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onQuit: () -> Void = {}

    var body: some View {
        let health = store.health
        let t = store.thermal
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                HealthOrb(score: health.score)
                    .scaleEffect(0.46)
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(health.score)")
                            .numberStyle(size: 22)
                            .foregroundStyle(Theme.textPrimary)
                        Text(health.label)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text(health.issue)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(store.info.chip)
                    Text("已运行 \(Format.uptime(since: store.info.bootDate))")
                }
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
            }

            Divider().overlay(Theme.cardStroke)

            VStack(spacing: 11) {
                PanelRow(icon: "cpu", title: "CPU", fraction: store.cpu.total, color: Theme.green,
                         value: "\(Format.percent(store.cpu.total))%",
                         detail: t.cpuTemp.map { "\(Format.temp($0))°C" })
                PanelRow(icon: "square.stack.3d.up", title: "GPU", fraction: store.gpu.usage ?? 0, color: Theme.gold,
                         value: store.gpu.usage.map { "\(Format.percent($0))%" } ?? "--",
                         detail: t.gpuTemp.map { "\(Format.temp($0))°C" })
                PanelRow(icon: "memorychip", title: "内存", fraction: store.memory.usage, color: Theme.gold,
                         value: "\(Format.percent(store.memory.usage))%",
                         detail: Format.memoryGB(store.memory.used))
                PanelRow(icon: "internaldrive", title: "磁盘", fraction: store.disk.usedFraction, color: Theme.coral,
                         value: Format.diskGB(store.disk.free), detail: "可用")
            }

            HStack(spacing: 0) {
                stat("arrow.down", Format.rate(store.network.downRate))
                stat("arrow.up", Format.rate(store.network.upRate))
                stat("fan", fanText)
                stat("bolt", Format.watts(t.systemPower) ?? "--")
            }

            Divider().overlay(Theme.cardStroke)

            if !t.fans.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "fan")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.gold)
                        Text("风扇控制")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text(FanText.status(control: store.fanControl, spinning: t.fans.contains { $0.rpm > 0 }))
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                    }
                    FanControlStrip(control: store.fanControl, compact: true)
                }

                Divider().overlay(Theme.cardStroke)
            }

            HStack(spacing: 8) {
                Button(action: onOpenDashboard) {
                    Label("打开主窗口", systemImage: "macwindow")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PanelButtonStyle(prominent: true))
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(PanelButtonStyle())
                .help("设置")
                Button(action: onQuit) {
                    Image(systemName: "power")
                }
                .buttonStyle(PanelButtonStyle())
                .help("退出 MacMonitor")
            }
        }
        .padding(16)
        .frame(width: 320)
        .background(LinearGradient(colors: [Theme.backgroundTop, Theme.backgroundBottom],
                                   startPoint: .top, endPoint: .bottom))
        .preferredColorScheme(appearance.colorScheme)
    }

    private var fanText: String {
        let fans = store.thermal.fans
        guard !fans.isEmpty else { return "无风扇" }
        let maxRPM = fans.map(\.rpm).max() ?? 0
        return maxRPM > 0 ? "\(Format.rpm(maxRPM)) RPM" : "停转"
    }

    private func stat(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.gold)
            Text(text)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PanelRow: View {
    let icon: String
    let title: String
    let fraction: Double
    let color: Color
    let value: String
    var detail: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(Theme.gold)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 34, alignment: .leading)
            ProgressBar(value: fraction, color: color)
                .frame(height: 6)
            Text(value)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 58, alignment: .trailing)
            Text(detail ?? "")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 64, alignment: .trailing)
        }
    }
}

private struct PanelButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(prominent ? Theme.onAccent : Theme.textSecondary)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(prominent ? AnyShapeStyle(Theme.gold.gradient) : AnyShapeStyle(Theme.controlFill))
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 7))
    }
}

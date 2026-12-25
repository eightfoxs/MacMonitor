import SwiftUI

struct HealthCard: View {
    let store: MetricsStore

    var body: some View {
        let health = store.health
        let info = store.info
        CardShell(icon: "sun.max", title: "健康度") {
            Badge(text: info.chip)
            Badge(text: "\(info.memoryBytes / 1_073_741_824) GB")
            Badge(text: info.osVersion)
        } content: {
            // 球体浮在右侧，不参与排版，避免把底部文字挤出卡片
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(health.score)")
                        .numberStyle(size: 30)
                        .foregroundStyle(Theme.textPrimary)
                    Text(health.label)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(health.issue)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
                FooterRow(left: "已运行 \(Format.uptime(since: info.bootDate)) · \(Format.bootDate(info.bootDate)) 开机")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .trailing) {
                HealthOrb(score: health.score)
                    .padding(.trailing, 4)
                    .offset(y: -10)
            }
        }
    }
}

struct CPUCard: View {
    let store: MetricsStore

    var body: some View {
        let cpu = store.cpu
        let temp = store.thermal.cpuTemp
        CardShell(icon: "cpu", title: "CPU") {
            if let temp { Badge(text: "\(Format.temp(temp))°C", tone: Badge.tone(forTemp: temp)) }
        } content: {
            MetricBody(value: Format.percent(cpu.total), unit: "%",
                       footerLeft: Format.load(cpu.total, watts: store.power.cpu),
                       footerRight: "P \(Format.percent(cpu.pCores))% · E \(Format.percent(cpu.eCores))%") {
                CoreBars(cores: cpu.cores, efficiencyCount: cpu.efficiencyCount)
            }
        }
    }
}

struct GPUCard: View {
    let store: MetricsStore

    var body: some View {
        let usage = store.gpu.usage
        let temp = store.thermal.gpuTemp
        CardShell(icon: "square.stack.3d.up", title: "GPU") {
            if let temp { Badge(text: "\(Format.temp(temp))°C", tone: Badge.tone(forTemp: temp)) }
        } content: {
            MetricBody(value: usage.map(Format.percent) ?? "--", unit: "%",
                       footerLeft: usage.map { Format.load($0, watts: store.power.gpu) } ?? "无法读取",
                       footerRight: store.gpuCores.map { "\($0) 核" } ?? "") {
                Sparkline(values: store.gpuHistory, color: Theme.gold)
            }
        }
    }
}

struct MemoryCard: View {
    let store: MetricsStore

    var body: some View {
        let mem = store.memory
        CardShell(icon: "memorychip", title: "内存") {
            CleanButton(cleaner: store.memoryCleaner)
            switch mem.pressure {
            case .normal: Badge(text: "压力正常", tone: .good)
            case .warning: Badge(text: "压力偏高", tone: .warn)
            case .critical: Badge(text: "压力严重", tone: .danger)
            }
        } content: {
            MetricBody(value: Format.percent(mem.usage), unit: "%",
                       footerLeft: "\(Format.memoryGB(mem.used)) · 交换空间 \(Format.swapGB(mem.swapUsed))") {
                Sparkline(values: store.memoryHistory, color: Theme.gold, filled: true)
            }
        }
    }
}

/// 内存卡片标题栏上的「清理」按钮，清理后几秒内显示结果
private struct CleanButton: View {
    let cleaner: MemoryCleaner

    var body: some View {
        Button(action: cleaner.clean) {
            HStack(spacing: 3) {
                if cleaner.isCleaning {
                    ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: 10, height: 10)
                } else if cleaner.result == nil {
                    Image(systemName: "sparkles").font(.system(size: 9, weight: .semibold))
                }
                Text(cleaner.isCleaning ? "清理中" : cleaner.result ?? "清理")
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(Theme.teal)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.teal.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(cleaner.isCleaning)
        .help(cleaner.isReady
              ? "清空文件缓存，释放非活跃内存（sudo purge）。macOS 会自动管理内存，一般只在内存紧张时有用。"
              : "清理内存需要先安装系统助手（需要管理员密码）")
    }
}

struct TemperatureCard: View {
    let store: MetricsStore

    var body: some View {
        let t = store.thermal
        let hottest = [t.cpuTemp, t.gpuTemp].compactMap { $0 }.max()
        CardShell(icon: "thermometer.medium", title: "温度") {
            switch hottest {
            case nil: Badge(text: "无法读取")
            case let v? where v >= 90: Badge(text: "过热", tone: .danger)
            case let v? where v >= 75: Badge(text: "偏高", tone: .warn)
            default: Badge(text: "正常", tone: .good)
            }
        } content: {
            HStack(alignment: .firstTextBaseline, spacing: 20) {
                BigValue(value: Format.temp(t.cpuTemp), unit: "° CPU")
                BigValue(value: Format.temp(t.gpuTemp), unit: "° GPU")
            }
            // 30°C ~ 100°C 映射到进度条
            ProgressBar(value: ((hottest ?? 30) - 30) / 70, color: Theme.tempColor(hottest))
                .padding(.top, 14)
            Spacer(minLength: 0)
            FooterRow(left: "\(store.info.chip) · 5 分钟内峰值 \(Format.temp(store.peakTemp5m))°C",
                      right: Format.watts(t.systemPower).map { "整机 \($0)" } ?? "")
        }
    }
}

struct DiskCard: View {
    let store: MetricsStore

    var body: some View {
        let disk = store.disk
        let free = Format.diskGB(disk.free).split(separator: " ")
        CardShell(icon: "internaldrive", title: "可用空间") {
            Badge(text: Format.diskGB(disk.total))
        } content: {
            BigValue(value: String(free.first ?? "--"), unit: String(free.last ?? ""))
            ProgressBar(value: disk.usedFraction, color: Theme.coral)
                .padding(.top, 14)
            Spacer(minLength: 0)
            FooterRow(left: "读 \(Format.rate(disk.readRate)) · 写 \(Format.rate(disk.writeRate))")
        }
    }
}

struct NetworkCard: View {
    let store: MetricsStore

    var body: some View {
        let net = store.network
        let down = Format.rateParts(net.downRate)
        CardShell(icon: "globe", title: "网络") {
            Badge(text: net.kind)
        } content: {
            MetricBody(value: down.value, unit: down.unit,
                       footerLeft: "上传 \(Format.rate(net.upRate))") {
                MirroredSparkline(up: store.upHistory, down: store.downHistory, color: Theme.blue)
            }
        }
    }
}

struct FanCard: View {
    let store: MetricsStore

    var body: some View {
        let fans = store.thermal.fans
        let control = store.fanControl
        let spinning = fans.contains { $0.rpm > 0 }
        CardShell(icon: "fan", title: "风扇") {
            if control.target != nil { Badge(text: "手动", tone: .warn) }
            if fans.isEmpty {
                Badge(text: "无风扇")
            } else if spinning {
                Badge(text: "转速 \(Format.percent(fans.map(\.fraction).max() ?? 0))%")
            } else {
                Badge(text: "已停转", tone: .good)
            }
        } content: {
            // 内容比别的卡片多，自己控制间距（CardShell 默认每项间隔 14）
            VStack(alignment: .leading, spacing: 0) {
                if fans.isEmpty {
                    BigValue(value: "--", unit: "RPM")
                    Spacer(minLength: 0)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: fans.count > 1 ? 12 : 18) {
                        ForEach(Array(fans.enumerated()), id: \.offset) { _, fan in
                            BigValue(value: Format.rpm(fan.rpm), unit: "RPM", size: fans.count > 1 ? 24 : 30)
                        }
                    }
                    VStack(spacing: 5) {
                        ForEach(Array(fans.enumerated()), id: \.offset) { _, fan in
                            ProgressBar(value: fan.fraction, color: Theme.teal)
                        }
                    }
                    .padding(.top, 10)
                    Spacer(minLength: 8)
                    FanControlStrip(control: control)
                    // 自定义模式多一行滑杆，正常时省略底部说明，但发生错误时必须展示错误提示
                    if !(control.isReady && control.mode == .fixed) {
                        FooterRow(left: FanText.status(control: control, spinning: spinning),
                                  right: "最高 " + fans.map { Format.rpm($0.max) }.joined(separator: " / "))
                            .padding(.top, 8)
                    } else if let error = control.lastError {
                        Text("⚠︎ " + error)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.coral)
                            .lineLimit(1)
                            .padding(.top, 4)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

/// 风扇当前由谁控制、在做什么
@MainActor
enum FanText {
    static func status(control: FanControl, spinning: Bool) -> String {
        if let error = control.lastError { return "⚠︎ " + error }
        guard control.isReady, control.mode != .auto else {
            return spinning ? "由系统自动调节" : "低温停转属正常"
        }
        guard let target = control.target else { return "\(control.mode.title) · 温度不高，系统调节" }
        switch control.mode {
        case .full: return "全速运行"
        case .fixed: return "固定 \(Format.percent(target))%"
        default: return "\(control.mode.title)曲线 · 目标 \(Format.percent(target))%"
        }
    }
}

import AppKit
import SwiftUI

struct DashboardView: View {
    let store: MetricsStore
    let settings: AppSettings

    var body: some View {
        VStack(spacing: Theme.spacing) {
            HeaderBar()
            ForEach(Array(Self.rows(settings.visibleCards).enumerated()), id: \.offset) { _, row in
                WeightedRow {
                    ForEach(row) { kind in
                        card(kind).cardWeight(kind.weight)
                    }
                }
            }
            ProcessListView(processes: store.processes)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .frame(minWidth: 1100, minHeight: 720)
        .background(WindowBackground())
        .preferredColorScheme(settings.appearance.colorScheme)
    }

    @ViewBuilder
    private func card(_ kind: CardKind) -> some View {
        switch kind {
        case .health: HealthCard(store: store)
        case .cpu: CPUCard(store: store)
        case .gpu: GPUCard(store: store)
        case .memory: MemoryCard(store: store)
        case .temperature: TemperatureCard(store: store)
        case .disk: DiskCard(store: store)
        case .network: NetworkCard(store: store)
        case .fan: FanCard(store: store)
        }
    }

    /// 每行最多 4 张，行数确定后尽量平均分配（6 张 → 3+3，而不是 4+2）
    static func rows(_ cards: [CardKind]) -> [[CardKind]] {
        guard !cards.isEmpty else { return [] }
        let rowCount = (cards.count + 3) / 4
        let base = cards.count / rowCount, extra = cards.count % rowCount
        var result: [[CardKind]] = [], index = 0
        for r in 0..<rowCount {
            let n = base + (r < extra ? 1 : 0)
            result.append(Array(cards[index..<index + n]))
            index += n
        }
        return result
    }
}

private struct HeaderBar: View {
    var body: some View {
        ZStack {
            title
            HStack {
                Spacer()
                Button {
                    NSApp.sendAction(#selector(AppDelegate.showSettings), to: nil, from: nil)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.controlFill, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.cardStroke))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("设置")
            }
        }
        .frame(height: 52)
    }

    private var title: some View {
        HStack(spacing: 10) {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 26, height: 26)
                .background(Theme.gold.gradient, in: Circle())
            Text("MacMonitor")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("系统状态")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.leading, 6)
        .padding(.trailing, 16)
        .padding(.vertical, 6)
        .background(Theme.controlFill, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.cardStroke))
    }
}

/// 毛玻璃 + 暖色渐变叠加（深色暖棕 / 浅色暖米）
struct WindowBackground: View {
    var opacity: Double = 0.9

    var body: some View {
        ZStack {
            // 离屏截图时 NSView 会被渲染成禁止符号，跳过
            if !DebugSnapshot.isRendering { VisualEffect() }
            LinearGradient(colors: [Theme.backgroundTop, Theme.backgroundBottom], startPoint: .top, endPoint: .bottom)
                .opacity(opacity)
        }
        .ignoresSafeArea()
    }
}

private struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

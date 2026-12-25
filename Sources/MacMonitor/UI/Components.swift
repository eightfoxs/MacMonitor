import SwiftUI

struct Badge: View {
    enum Tone { case neutral, good, warn, danger }

    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(background, in: RoundedRectangle(cornerRadius: 5))
    }

    private var foreground: Color {
        switch tone {
        case .neutral: Theme.textSecondary
        case .good: Theme.green
        case .warn: Theme.gold
        case .danger: Theme.coral
        }
    }

    /// 温度对应的标签色调
    static func tone(forTemp t: Double?) -> Tone {
        guard let t else { return .neutral }
        switch t {
        case ..<75: return .neutral
        case ..<90: return .warn
        default: return .danger
        }
    }

    private var background: Color {
        tone == .neutral ? Theme.controlFill : foreground.opacity(0.16)
    }
}

/// 卡片外壳：标题行 + 内容
struct CardShell<Badges: View, Content: View>: View {
    let icon: String
    let title: String
    @ViewBuilder var badges: Badges
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.gold)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 8)
                HStack(spacing: 4) { badges }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: Theme.cardHeight, maxHeight: Theme.cardHeight, alignment: .topLeading)
        .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.cardStroke))
    }
}

/// 大号数字 + 单位
struct BigValue: View {
    let value: String
    var unit: String = ""
    var size: CGFloat = 30

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .numberStyle(size: size)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if !unit.isEmpty {
                Text(unit)
                    .font(.system(size: size >= 28 ? 14 : 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}

/// 底部一行说明，左右两段
struct FooterRow: View {
    let left: String
    var right: String = ""

    var body: some View {
        HStack {
            Text(left)
            Spacer(minLength: 6)
            if !right.isEmpty { Text(right) }
        }
        .font(.system(size: 12).monospacedDigit())
        .foregroundStyle(Theme.textSecondary)
        .lineLimit(1)
    }
}

/// 数字 / 图表 / 底部说明的标准三段式
struct MetricBody<Visual: View>: View {
    let value: String
    let unit: String
    let footerLeft: String
    var footerRight: String = ""
    @ViewBuilder var visual: Visual

    var body: some View {
        BigValue(value: value, unit: unit)
        visual
            .frame(height: 36)
            .frame(maxWidth: .infinity)
        Spacer(minLength: 0)
        FooterRow(left: footerLeft, right: footerRight)
    }
}

struct ProgressBar: View {
    let value: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule()
                    .fill(color.gradient)
                    .frame(width: value > 0 ? max(8, geo.size.width * min(value, 1)) : 0)
            }
        }
        .frame(height: 8)
    }
}

/// 按权重分配宽度的横向布局（健康度、温度卡片更宽）
struct WeightedRow: Layout {
    var spacing: CGFloat = Theme.spacing

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.width ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let weights = subviews.map { $0[CardWeight.self] }
        let total = weights.reduce(0, +)
        guard total > 0 else { return }
        let available = max(0, bounds.width - spacing * CGFloat(max(subviews.count - 1, 0)))
        var x = bounds.minX
        for (view, w) in zip(subviews, weights) {
            let width = available * w / total
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

struct CardWeight: LayoutValueKey {
    static let defaultValue: CGFloat = 1
}

extension View {
    func cardWeight(_ w: CGFloat) -> some View { layoutValue(key: CardWeight.self, value: w) }
}

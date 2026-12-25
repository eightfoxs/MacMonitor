import SwiftUI

/// 显示最近 60 个点（2 秒间隔 = 2 分钟），不足时靠右对齐。
/// 不用 Swift Charts：数据量很小，直接画 Path 开销低得多。
private let visiblePoints = 60

/// 平滑折线：相邻点用中点做二次曲线
private struct LineShape: Shape {
    let values: [Double]
    let maxValue: Double
    var mirrored = false   // 向下画（网络上传）
    var closed = false     // 闭合成面积

    func path(in rect: CGRect) -> Path {
        let slice = values.suffix(visiblePoints)
        guard slice.count > 1, maxValue > 0 else { return Path() }
        let step = rect.width / CGFloat(visiblePoints - 1)
        let startX = rect.maxX - step * CGFloat(slice.count - 1)
        let baseY = mirrored ? rect.minY : rect.maxY
        let points = slice.enumerated().map { i, v -> CGPoint in
            let h = rect.height * CGFloat(min(max(v / maxValue, 0), 1))
            return CGPoint(x: startX + step * CGFloat(i), y: mirrored ? baseY + h : baseY - h)
        }

        var path = Path()
        path.move(to: points[0])
        for i in 1..<points.count {
            let mid = CGPoint(x: (points[i - 1].x + points[i].x) / 2, y: (points[i - 1].y + points[i].y) / 2)
            path.addQuadCurve(to: mid, control: points[i - 1])
        }
        path.addLine(to: points[points.count - 1])
        if closed {
            path.addLine(to: CGPoint(x: points[points.count - 1].x, y: baseY))
            path.addLine(to: CGPoint(x: points[0].x, y: baseY))
            path.closeSubpath()
        }
        return path
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color
    var filled = false
    /// nil 表示按数据自动缩放
    var maxValue: Double? = 1

    var body: some View {
        let top = maxValue ?? max(values.suffix(visiblePoints).max() ?? 1, 1) * 1.15
        ZStack {
            if filled {
                LineShape(values: values, maxValue: top, closed: true)
                    .fill(LinearGradient(colors: [color.opacity(0.45), color.opacity(0.02)],
                                         startPoint: .top, endPoint: .bottom))
            }
            LineShape(values: values, maxValue: top)
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}

/// 网络：下载在上、上传在下，以中线为轴
struct MirroredSparkline: View {
    let up: [Double]
    let down: [Double]
    let color: Color

    var body: some View {
        let top = max(max(down.suffix(visiblePoints).max() ?? 0, up.suffix(visiblePoints).max() ?? 0), 1024) * 1.1
        let style = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
        VStack(spacing: 0) {
            LineShape(values: down, maxValue: top).stroke(color, style: style)
            Rectangle().fill(color.opacity(0.35)).frame(height: 1)
            LineShape(values: up, maxValue: top, mirrored: true).stroke(color.opacity(0.65), style: style)
        }
    }
}

/// CPU 每核柱状图，E 核颜色偏青
struct CoreBars: View {
    let cores: [Double]
    let efficiencyCount: Int

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(cores.enumerated()), id: \.offset) { i, v in
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 2).fill(Theme.track)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(i < efficiencyCount ? Theme.teal : Theme.green)
                            .frame(height: max(3, geo.size.height * min(v, 1)))
                    }
                }
            }
        }
    }
}

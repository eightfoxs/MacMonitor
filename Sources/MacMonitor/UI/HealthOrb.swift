import SwiftUI

/// 健康度旁边的发光球体，颜色随分数变化。
/// 不做持续旋转：实测会让整个窗口每帧重绘，CPU 占用 20% 以上。
struct HealthOrb: View {
    let score: Int

    var body: some View {
        let p = palette
        ZStack {
            // 光晕限制在 frame 内，避免盖住标题行的标签
            Circle()
                .fill(RadialGradient(colors: [p.glow.opacity(0.45), .clear], center: .center, startRadius: 36, endRadius: 52))
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [p.core, p.mid, p.edge], center: UnitPoint(x: 0.4, y: 0.38),
                                         startRadius: 2, endRadius: 44))
                OrbTexture(color: p.core)
                    .clipShape(Circle())
                    .blendMode(.softLight)
                Circle()
                    .strokeBorder(p.core.opacity(0.35), lineWidth: 1)
            }
            .padding(14)
        }
        .frame(width: 104, height: 104)
        .drawingGroup()
        .animation(.easeInOut(duration: 1), value: score)
    }

    private var palette: (core: Color, mid: Color, edge: Color, glow: Color) {
        switch score {
        case 80...:
            (Color(red: 1.0, green: 0.92, blue: 0.55), Color(red: 0.98, green: 0.66, blue: 0.20),
             Color(red: 0.80, green: 0.36, blue: 0.08), Color(red: 1.0, green: 0.62, blue: 0.20))
        case 60..<80:
            (Color(red: 1.0, green: 0.80, blue: 0.40), Color(red: 0.95, green: 0.50, blue: 0.14),
             Color(red: 0.70, green: 0.24, blue: 0.06), Color(red: 1.0, green: 0.48, blue: 0.14))
        default:
            (Color(red: 1.0, green: 0.62, blue: 0.40), Color(red: 0.88, green: 0.30, blue: 0.16),
             Color(red: 0.56, green: 0.12, blue: 0.08), Color(red: 0.95, green: 0.30, blue: 0.20))
        }
    }
}

/// 固定种子的斑点纹理，模拟表面
private struct OrbTexture: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: 42)
            for _ in 0..<70 {
                let r = CGFloat.random(in: 3...14, using: &rng)
                let x = CGFloat.random(in: 0...size.width, using: &rng)
                let y = CGFloat.random(in: 0...size.height, using: &rng)
                let alpha = Double.random(in: 0.15...0.6, using: &rng)
                let dark = Bool.random(using: &rng)
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 1.4)),
                         with: .color(dark ? .black.opacity(alpha * 0.6) : color.opacity(alpha)))
            }
        }
        .blur(radius: 3)
    }
}

private struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

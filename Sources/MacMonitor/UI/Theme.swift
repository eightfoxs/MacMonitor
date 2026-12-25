import AppKit
import SwiftUI

/// 暖色调语义配色：深色为暖棕琥珀，浅色为暖米纸感玻璃，自动响应外观切换
enum Theme {
    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    private static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    // 窗口背景渐变
    static let backgroundTop = dynamic(
        light: rgba(0.96, 0.93, 0.88),
        dark: rgba(0.30, 0.22, 0.11)
    )
    static let backgroundBottom = dynamic(
        light: rgba(0.91, 0.86, 0.79),
        dark: rgba(0.20, 0.15, 0.08)
    )

    // 卡片、控件、轨道与悬停材质
    static let cardFill = dynamic(
        light: rgba(1.00, 0.99, 0.97, 0.68),
        dark: rgba(1.00, 1.00, 1.00, 0.045)
    )
    static let cardStroke = dynamic(
        light: rgba(0.38, 0.28, 0.16, 0.13),
        dark: rgba(1.00, 1.00, 1.00, 0.08)
    )
    static let controlFill = dynamic(
        light: rgba(0.38, 0.28, 0.16, 0.08),
        dark: rgba(1.00, 1.00, 1.00, 0.07)
    )
    static let rowHover = dynamic(
        light: rgba(0.38, 0.28, 0.16, 0.06),
        dark: rgba(1.00, 1.00, 1.00, 0.05)
    )
    static let track = dynamic(
        light: rgba(0.38, 0.28, 0.16, 0.11),
        dark: rgba(1.00, 1.00, 1.00, 0.08)
    )
    static let scrollbarTrack = dynamic(
        light: rgba(0.38, 0.28, 0.16, 0.05),
        dark: rgba(1.00, 1.00, 1.00, 0.03)
    )
    static let scrollbarTrackActive = dynamic(
        light: rgba(0.38, 0.28, 0.16, 0.12),
        dark: rgba(1.00, 1.00, 1.00, 0.08)
    )

    // 文字层级
    static let textPrimary = dynamic(
        light: rgba(0.18, 0.13, 0.08),
        dark: rgba(0.98, 0.95, 0.89)
    )
    static let textSecondary = dynamic(
        light: rgba(0.27, 0.20, 0.13, 0.78),
        dark: rgba(0.86, 0.80, 0.70, 0.75)
    )
    static let textTertiary = dynamic(
        light: rgba(0.32, 0.24, 0.16, 0.56),
        dark: rgba(0.86, 0.80, 0.70, 0.50)
    )
    /// 高亮按钮（暖金 / 青色底）上的前景文字
    static let onAccent = dynamic(
        light: rgba(0.99, 0.98, 0.95),
        dark: rgba(0.19, 0.14, 0.07)
    )

    // 强调色（浅色略压深以保证清晰可读）
    static let green = dynamic(
        light: rgba(0.18, 0.54, 0.36),
        dark: rgba(0.36, 0.70, 0.52)
    )
    static let teal = dynamic(
        light: rgba(0.17, 0.48, 0.54),
        dark: rgba(0.42, 0.66, 0.70)
    )
    static let gold = dynamic(
        light: rgba(0.71, 0.49, 0.15),
        dark: rgba(0.86, 0.70, 0.40)
    )
    static let coral = dynamic(
        light: rgba(0.78, 0.29, 0.24),
        dark: rgba(0.88, 0.45, 0.40)
    )
    static let blue = dynamic(
        light: rgba(0.19, 0.47, 0.68),
        dark: rgba(0.40, 0.68, 0.86)
    )
    static let amber = dynamic(
        light: rgba(0.82, 0.44, 0.10),
        dark: rgba(0.95, 0.62, 0.25)
    )

    /// 温度条颜色：绿 → 金 → 红
    static func tempColor(_ t: Double?) -> Color {
        guard let t else { return green }
        switch t {
        case ..<70: return green
        case ..<85: return gold
        default: return coral
        }
    }

    static let cardHeight: CGFloat = 196
    static let corner: CGFloat = 14
    static let spacing: CGFloat = 12
}

extension View {
    func numberStyle(size: CGFloat) -> some View {
        font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
    }
}

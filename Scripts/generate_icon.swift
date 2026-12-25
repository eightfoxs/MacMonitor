#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 生成 MacMonitor 应用图标（Resources/AppIcon.icns），配色与 Theme.swift 保持一致。
/// 直接写出标准 Apple ICNS 容器（PNG 分块），不依赖 iconutil 或外部工具。
/// 用法：swift Scripts/generate_icon.swift

let root = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent()
    .deletingLastPathComponent()
let resourcesDir = root.appendingPathComponent("Resources")
let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")
try FileManager.default.createDirectory(at: resourcesDir, withIntermediateDirectories: true)

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [r, g, b, a])!
}

func renderIconPNG(pixels: Int) -> Data {
    let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let scale = CGFloat(pixels) / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    // macOS 标准圆角矩形画布（1024 内留边 100，主体 824×824）
    let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = CGPath(roundedRect: iconRect, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // 1. 底部柔和投影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: color(0, 0, 0, 0.45))
    ctx.addPath(squircle)
    ctx.setFillColor(color(0.14, 0.10, 0.05, 1))
    ctx.fillPath()
    ctx.restoreGState()

    // 2. 暖棕背景渐变 + 中心暖金微光（裁切在圆角矩形内）
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let bgColors = [color(0.30, 0.22, 0.11, 1), color(0.19, 0.14, 0.07, 1), color(0.12, 0.08, 0.04, 1)] as CFArray
    let bgGrad = CGGradient(colorsSpace: sRGB, colors: bgColors, locations: [0, 0.58, 1])!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    let glowColors = [color(0.95, 0.68, 0.28, 0.30), color(0.86, 0.56, 0.20, 0.10), color(0.86, 0.56, 0.20, 0)] as CFArray
    let glowGrad = CGGradient(colorsSpace: sRGB, colors: glowColors, locations: [0, 0.45, 1])!
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: 512, y: 540), startRadius: 10,
        endCenter: CGPoint(x: 512, y: 512), endRadius: 420,
        options: []
    )

    // 内圈玻璃高光描边
    let innerRect = iconRect.insetBy(dx: 5, dy: 5)
    let innerPath = CGPath(roundedRect: innerRect, cornerWidth: 180, cornerHeight: 180, transform: nil)
    ctx.addPath(innerPath)
    ctx.setStrokeColor(color(0.98, 0.92, 0.80, 0.16))
    ctx.setLineWidth(6)
    ctx.strokePath()

    // 3. 仪表盘底座圆盘
    let center = CGPoint(x: 512, y: 500)
    let dialBgRect = CGRect(x: center.x - 316, y: center.y - 316, width: 632, height: 632)
    ctx.setFillColor(color(0.06, 0.04, 0.02, 0.34))
    ctx.fillEllipse(in: dialBgRect)
    ctx.setStrokeColor(color(0.98, 0.93, 0.82, 0.08))
    ctx.setLineWidth(3)
    ctx.strokeEllipse(in: dialBgRect)

    // 4. 250° 仪表轨道（左下 215° 顺时针到右下 -35°）
    let radius: CGFloat = 248
    let startDeg: CGFloat = 215
    let endDeg: CGFloat = -35
    let activeFraction: CGFloat = 0.68
    let activeEndDeg = startDeg - (startDeg - endDeg) * activeFraction

    func rad(_ deg: CGFloat) -> CGFloat { deg * .pi / 180 }

    // 轨道底色
    ctx.saveGState()
    ctx.setLineCap(.round)
    ctx.setLineWidth(44)
    ctx.setStrokeColor(color(1, 0.96, 0.88, 0.10))
    ctx.addArc(center: center, radius: radius, startAngle: rad(startDeg), endAngle: rad(endDeg), clockwise: true)
    ctx.strokePath()
    ctx.restoreGState()

    // 激活弧线（多段平滑过渡：青绿 -> 暖金 -> 亮琥珀）
    let segments = 96
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 24, color: color(0.95, 0.68, 0.25, 0.45))
    ctx.setLineCap(.round)
    ctx.setLineWidth(44)
    for i in 0..<segments {
        let t0 = CGFloat(i) / CGFloat(segments)
        let t1 = CGFloat(i + 1) / CGFloat(segments)
        let a0 = rad(startDeg - (startDeg - activeEndDeg) * t0)
        let a1 = rad(startDeg - (startDeg - activeEndDeg) * t1)
        let tm = (t0 + t1) * 0.5

        let (r, g, b): (CGFloat, CGFloat, CGFloat)
        if tm < 0.55 {
            let k = tm / 0.55
            r = 0.36 + (0.88 - 0.36) * k
            g = 0.70 + (0.72 - 0.70) * k
            b = 0.52 + (0.40 - 0.52) * k
        } else {
            let k = (tm - 0.55) / 0.45
            r = 0.88 + (0.98 - 0.88) * k
            g = 0.72 + (0.68 - 0.72) * k
            b = 0.40 + (0.28 - 0.40) * k
        }
        ctx.setStrokeColor(color(r, g, b, 1))
        ctx.addArc(center: center, radius: radius, startAngle: a0, endAngle: a1, clockwise: true)
        ctx.strokePath()
    }
    ctx.restoreGState()

    // 5. 刻度点（13 格）
    let tickCount = 13
    for i in 0..<tickCount {
        let t = CGFloat(i) / CGFloat(tickCount - 1)
        let angle = rad(startDeg - (startDeg - endDeg) * t)
        let isMajor = i % 3 == 0
        let outerR: CGFloat = 192
        let innerR: CGFloat = isMajor ? 168 : 176
        let p0 = CGPoint(x: center.x + cos(angle) * innerR, y: center.y + sin(angle) * innerR)
        let p1 = CGPoint(x: center.x + cos(angle) * outerR, y: center.y + sin(angle) * outerR)
        ctx.setLineCap(.round)
        ctx.setLineWidth(isMajor ? 8 : 5)
        let lit = t <= activeFraction + 0.02
        ctx.setStrokeColor(lit ? color(0.98, 0.93, 0.82, isMajor ? 0.75 : 0.45) : color(0.98, 0.93, 0.82, 0.16))
        ctx.move(to: p0)
        ctx.addLine(to: p1)
        ctx.strokePath()
    }

    // 6. 指针
    let needleAngle = rad(activeEndDeg)
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: needleAngle)
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 16, color: color(0, 0, 0, 0.48))

    let needle = CGMutablePath()
    needle.move(to: CGPoint(x: -36, y: -14))
    needle.addLine(to: CGPoint(x: 196, y: -4.5))
    needle.addArc(center: CGPoint(x: 196, y: 0), radius: 4.5, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
    needle.addLine(to: CGPoint(x: -36, y: 14))
    needle.closeSubpath()

    ctx.addPath(needle)
    ctx.clip()
    let needleColors = [color(1.0, 0.97, 0.90, 1), color(0.92, 0.78, 0.50, 1)] as CFArray
    let needleGrad = CGGradient(colorsSpace: sRGB, colors: needleColors, locations: [0, 1])!
    ctx.drawLinearGradient(needleGrad, start: CGPoint(x: -36, y: 14), end: CGPoint(x: -36, y: -14), options: [])
    ctx.restoreGState()

    // 7. 中心金环轴帽
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: color(0, 0, 0, 0.5))
    let hubRect = CGRect(x: center.x - 42, y: center.y - 42, width: 84, height: 84)
    ctx.addEllipse(in: hubRect)
    ctx.clip()
    let hubColors = [color(0.96, 0.84, 0.58, 1), color(0.76, 0.56, 0.28, 1)] as CFArray
    let hubGrad = CGGradient(colorsSpace: sRGB, colors: hubColors, locations: [0, 1])!
    ctx.drawLinearGradient(hubGrad, start: CGPoint(x: center.x, y: center.y + 42), end: CGPoint(x: center.x, y: center.y - 42), options: [])
    ctx.restoreGState()

    let coreRect = CGRect(x: center.x - 18, y: center.y - 18, width: 36, height: 36)
    ctx.setFillColor(color(0.16, 0.11, 0.06, 1))
    ctx.fillEllipse(in: coreRect)

    // 8. 底部 5 根监控柱状微标（呼应多核负载条）
    let bars: [(CGFloat, CGColor)] = [
        (36, color(0.42, 0.66, 0.70, 0.92)),
        (56, color(0.36, 0.70, 0.52, 0.95)),
        (76, color(0.86, 0.70, 0.40, 0.98)),
        (60, color(0.95, 0.62, 0.25, 0.95)),
        (42, color(0.88, 0.45, 0.40, 0.92)),
    ]
    let barWidth: CGFloat = 22
    let barGap: CGFloat = 16
    let totalW = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * barGap
    let startX = center.x - totalW / 2
    let baseY: CGFloat = 248
    for (idx, bar) in bars.enumerated() {
        let x = startX + CGFloat(idx) * (barWidth + barGap)
        let rect = CGRect(x: x, y: baseY, width: barWidth, height: bar.0)
        let path = CGPath(roundedRect: rect, cornerWidth: 11, cornerHeight: 11, transform: nil)
        ctx.addPath(path)
        ctx.setFillColor(bar.1)
        ctx.fillPath()
    }

    ctx.restoreGState()

    let image = ctx.makeImage()!
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fputs("PNG 编码失败\n", stderr)
        exit(1)
    }
    return data as Data
}

// 标准 macOS ICNS PNG 分块定义（涵盖 16~512 的 1x / 2x）
let chunks: [(String, Int)] = [
    ("icp4", 16),    // 16x16
    ("ic11", 32),    // 16x16@2x
    ("icp5", 32),    // 32x32
    ("ic12", 64),    // 32x32@2x
    ("ic07", 128),   // 128x128
    ("ic13", 256),   // 128x128@2x
    ("ic08", 256),   // 256x256
    ("ic14", 512),   // 256x256@2x
    ("ic09", 512),   // 512x512
    ("ic10", 1024),  // 512x512@2x
]

var pngCache: [Int: Data] = [:]
var body = Data()

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

for (fourCC, px) in chunks {
    let png = pngCache[px] ?? {
        let rendered = renderIconPNG(pixels: px)
        pngCache[px] = rendered
        return rendered
    }()
    body.append(contentsOf: fourCC.utf8)
    appendUInt32BE(UInt32(8 + png.count), to: &body)
    body.append(png)
}

var icns = Data("icns".utf8)
appendUInt32BE(UInt32(8 + body.count), to: &icns)
icns.append(body)
try icns.write(to: icnsURL, options: .atomic)
print("已生成 \(icnsURL.path)（\(icns.count) 字节）")

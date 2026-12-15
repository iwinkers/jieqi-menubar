import AppKit
import CoreText

let args = CommandLine.arguments
let outDir = URL(fileURLWithPath: args.last!)
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

// MARK: - 形状：macOS 超椭圆（连续曲率圆角）

func squircle(in rect: CGRect, exponent: CGFloat = 6.6, steps: Int = 1440) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX, cy = rect.midY
    let a = rect.width / 2, b = rect.height / 2
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * copysign(pow(abs(c), 2 / exponent), c)
        let y = cy + b * copysign(pow(abs(s), 2 / exponent), s)
        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha).cgColor
}

func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
               colors: colors as CFArray,
               locations: locations)!
}

// MARK: - 文字轮廓：按墨迹包围盒排布，避免行距造成的视觉偏移

func textPath(_ font: NSFont, gap: CGFloat) -> CGPath {
    let ct = font as CTFont
    let chars = Array("节气".utf16)
    var glyphs = [CGGlyph](repeating: 0, count: chars.count)
    CTFontGetGlyphsForCharacters(ct, chars, &glyphs, chars.count)
    var advances = [CGSize](repeating: .zero, count: glyphs.count)
    CTFontGetAdvancesForGlyphs(ct, .horizontal, glyphs, &advances, glyphs.count)
    let out = CGMutablePath()
    var x: CGFloat = 0
    for (i, g) in glyphs.enumerated() {
        if let glyphPath = CTFontCreatePathForGlyph(ct, g, nil) {
            out.addPath(glyphPath, transform: CGAffineTransform(translationX: x, y: 0))
        }
        x += advances[i].width + gap
    }
    return out
}

// MARK: - 图标：宣纸底 + 苹方「节气」+ 朱红横线

func makeIcon(pixels: CGFloat) -> NSImage {
    let s = pixels
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS 图标网格：方形主体占画布约 80%，四周留出投影空间
    let body = CGRect(x: s * 0.098, y: s * 0.098, width: s * 0.804, height: s * 0.804)
    let shape = squircle(in: body)

    // 投影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.010),
                  blur: s * 0.019,
                  color: NSColor.black.withAlphaComponent(0.20).cgColor)
    ctx.addPath(shape)
    ctx.setFillColor(rgb(0xF2EADB))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()

    // 宣纸底：暖白渐变
    ctx.drawLinearGradient(gradient([rgb(0xFEFCF7), rgb(0xF7F0E4), rgb(0xEDE3D2)], [0, 0.5, 1]),
                           start: CGPoint(x: body.midX, y: body.maxY),
                           end: CGPoint(x: body.midX, y: body.minY),
                           options: [])

    // 纸纤维颗粒：小尺寸下会糊成噪点，只在 128px 以上绘制
    if s >= 128 {
        var seed: UInt64 = 20261216
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(1 << 31)
        }
        let count = Int(2600 * (s / 512) * (s / 512))
        let dot = max(1, s * 0.0032)
        ctx.setFillColor(rgb(0x8A7A5E, 0.05))
        for _ in 0..<count {
            let x = body.minX + rnd() * body.width
            let y = body.minY + rnd() * body.height
            ctx.fill(CGRect(x: x, y: y, width: dot, height: dot))
        }
    }

    // 边角暗角，压出纸的厚度
    ctx.drawRadialGradient(gradient([rgb(0xC7B394, 0), rgb(0xC7B394, 0.20)], [0.55, 1]),
                           startCenter: CGPoint(x: body.midX, y: body.midY),
                           startRadius: 0,
                           endCenter: CGPoint(x: body.midX, y: body.midY),
                           endRadius: body.width * 0.78,
                           options: [.drawsAfterEndLocation])

    // MARK: 文字与横线：整体作为一个色块垂直居中

    let compact = s <= 64
    let fontSize = body.width * (compact ? 0.44 : 0.42)
    let font = ["PingFangSC-Semibold", "PingFangSC-Medium", "HiraginoSansGB-W6", "STHeitiSC-Medium"]
        .compactMap { NSFont(name: $0, size: fontSize) }
        .first ?? NSFont.boldSystemFont(ofSize: fontSize)

    let glyphs = textPath(font, gap: fontSize * 0.05)
    let ink = glyphs.boundingBoxOfPath

    let barHeight = s * 0.013
    let barWidth = body.width * 0.30
    let barGap = ink.height * 0.20
    let blockHeight = ink.height + barGap + barHeight
    // 视觉重心略低于几何中心，抵消字形上重下轻
    let centerY = body.midY - blockHeight * 0.01
    let inkTopY = centerY + blockHeight / 2

    var shift = CGAffineTransform(translationX: body.midX - ink.midX, y: inkTopY - ink.maxY)
    ctx.addPath(glyphs.copy(using: &shift)!)
    ctx.setFillColor(rgb(0x211F1B))
    ctx.fillPath()

    // 朱红横线
    let barRect = CGRect(x: body.midX - barWidth / 2, y: inkTopY - blockHeight, width: barWidth, height: barHeight)
    ctx.setFillColor(rgb(0xB33A2B, 0.90))
    ctx.addPath(CGPath(roundedRect: barRect, cornerWidth: barHeight / 2, cornerHeight: barHeight / 2, transform: nil))
    ctx.fillPath()

    // 边缘高光圈：顶亮底暗，模拟玻璃折射
    let inset = body.insetBy(dx: s * 0.0042, dy: s * 0.0042)
    let ring = CGMutablePath()
    ring.addRect(body.insetBy(dx: -s, dy: -s))
    ring.addPath(squircle(in: inset))
    ctx.saveGState()
    ctx.addPath(ring)
    ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(gradient([rgb(0xFFFFFF, 0.85), rgb(0xFFFFFF, 0.05), rgb(0x8A7A5E, 0.12)], [0, 0.45, 1]),
                           start: CGPoint(x: body.midX, y: body.maxY),
                           end: CGPoint(x: body.midX, y: body.minY),
                           options: [])
    ctx.restoreGState()

    ctx.restoreGState()
    image.unlockFocus()
    return image
}

let specs: [(String, CGFloat)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]

for (name, pixels) in specs {
    let image = makeIcon(pixels: pixels)
    guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
          let data = rep.representation(using: .png, properties: [:]) else { continue }
    try? data.write(to: outDir.appendingPathComponent(name))
}
print("icons written to", outDir.path)

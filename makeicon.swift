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

// MARK: - 图标：墨绿底 + 手写体「节气」（白）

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
                  color: NSColor.black.withAlphaComponent(0.22).cgColor)
    ctx.addPath(shape)
    ctx.setFillColor(rgb(0x3E6B33))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()

    // 墨绿底：上浅下深的绿，接近系统绿色调
    ctx.drawLinearGradient(gradient([rgb(0x56853F), rgb(0x3B6630), rgb(0x2B4E24)], [0, 0.55, 1]),
                           start: CGPoint(x: body.midX, y: body.maxY),
                           end: CGPoint(x: body.midX, y: body.minY),
                           options: [])

    // 顶部柔光，压出体积感
    ctx.drawRadialGradient(gradient([rgb(0xFFFFFF, 0.10), rgb(0xFFFFFF, 0)], [0, 1]),
                           startCenter: CGPoint(x: body.midX, y: body.maxY - body.height * 0.12),
                           startRadius: 0,
                           endCenter: CGPoint(x: body.midX, y: body.maxY - body.height * 0.12),
                           endRadius: body.width * 0.72,
                           options: [.drawsAfterEndLocation])

    // MARK: 文字：手写体「节气」，按墨迹包围盒居中

    let compact = s <= 64
    let fontSize = body.width * (compact ? 0.50 : 0.46)
    let font = ["HanziPenSC-W5", "HanziPenSC-W3", "HannotateSC-W5", "STXingkaiSC-Bold", "PingFangSC-Semibold"]
        .compactMap { NSFont(name: $0, size: fontSize) }
        .first ?? NSFont.boldSystemFont(ofSize: fontSize)

    let glyphs = textPath(font, gap: fontSize * 0.045)
    let ink = glyphs.boundingBoxOfPath
    // 手写体字面上重下轻，视觉重心略上移
    let centerY = body.midY - ink.height * 0.015
    var shift = CGAffineTransform(translationX: body.midX - ink.midX, y: centerY - ink.midY)

    // 字下面一层极淡的暗影，避免纯白糊在绿底上发飘
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.004),
                  blur: s * 0.010,
                  color: NSColor.black.withAlphaComponent(0.18).cgColor)
    ctx.addPath(glyphs.copy(using: &shift)!)
    ctx.setFillColor(rgb(0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()

    // 边缘高光圈：顶亮底暗，模拟玻璃折射
    let inset = body.insetBy(dx: s * 0.0042, dy: s * 0.0042)
    let ring = CGMutablePath()
    ring.addRect(body.insetBy(dx: -s, dy: -s))
    ring.addPath(squircle(in: inset))
    ctx.saveGState()
    ctx.addPath(ring)
    ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(gradient([rgb(0xFFFFFF, 0.55), rgb(0xFFFFFF, 0.04), rgb(0x0E2410, 0.16)], [0, 0.45, 1]),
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

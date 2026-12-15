import AppKit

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

// MARK: - 图标：节气二字 + 系统风格玻璃底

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

    // 底部投影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.011),
                  blur: s * 0.020,
                  color: NSColor.black.withAlphaComponent(0.26).cgColor)
    ctx.addPath(shape)
    ctx.setFillColor(rgb(0x2C6096))
    ctx.fillPath()
    ctx.restoreGState()

    // 底色渐变：天青 → 暮蓝
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    let base = CGGradient(colorsSpace: space,
                          colors: [rgb(0x7DC9EE), rgb(0x3B7BC0), rgb(0x1E4B85)] as CFArray,
                          locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(base,
                           start: CGPoint(x: body.midX, y: body.maxY),
                           end: CGPoint(x: body.midX, y: body.minY),
                           options: [])

    // 右上暖光（太阳黄经的暗示，极淡）
    let warm = CGGradient(colorsSpace: space,
                          colors: [rgb(0xFFD08C, 0.26), rgb(0xFFD08C, 0)] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(warm,
                           startCenter: CGPoint(x: body.maxX - body.width * 0.13,
                                                y: body.maxY - body.height * 0.11),
                           startRadius: 0,
                           endCenter: CGPoint(x: body.maxX - body.width * 0.13,
                                              y: body.maxY - body.height * 0.11),
                           endRadius: body.width * 0.48,
                           options: [.drawsAfterEndLocation])

    // 左上柔光
    let sheen = CGGradient(colorsSpace: space,
                           colors: [rgb(0xFFFFFF, 0.16), rgb(0xFFFFFF, 0)] as CFArray,
                           locations: [0, 1])!
    ctx.drawRadialGradient(sheen,
                           startCenter: CGPoint(x: body.minX + body.width * 0.22,
                                                y: body.maxY - body.height * 0.10),
                           startRadius: 0,
                           endCenter: CGPoint(x: body.minX + body.width * 0.22,
                                              y: body.maxY - body.height * 0.10),
                           endRadius: body.width * 0.78,
                           options: [.drawsAfterEndLocation])

    // 底部内阴影，压出厚度
    let depth = CGGradient(colorsSpace: space,
                           colors: [rgb(0x0B2A4A, 0.30), rgb(0x0B2A4A, 0)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(depth,
                           start: CGPoint(x: body.midX, y: body.minY),
                           end: CGPoint(x: body.midX, y: body.minY + body.height * 0.34),
                           options: [])

    // 边缘高光圈：顶亮底暗，模拟玻璃折射
    let inset = body.insetBy(dx: s * 0.0042, dy: s * 0.0042)
    let ring = CGMutablePath()
    ring.addRect(body.insetBy(dx: -s, dy: -s))
    ring.addPath(squircle(in: inset))
    ctx.saveGState()
    ctx.addPath(ring)
    ctx.clip(using: .evenOdd)
    let rim = CGGradient(colorsSpace: space,
                         colors: [rgb(0xFFFFFF, 0.48), rgb(0xFFFFFF, 0.06), rgb(0xFFFFFF, 0.20)] as CFArray,
                         locations: [0, 0.42, 1])!
    ctx.drawLinearGradient(rim,
                           start: CGPoint(x: body.midX, y: body.maxY),
                           end: CGPoint(x: body.midX, y: body.minY),
                           options: [])
    ctx.restoreGState()
    ctx.restoreGState()

    // MARK: 文字「节气」

    // 小尺寸去掉字影、略放大字号，避免糊成一团
    let compact = s <= 64
    let fontSize = body.width * (compact ? 0.45 : 0.415)
    let font = ["HiraginoSans-W7", "HiraginoSansGB-W6", "PingFangSC-Semibold", "STHeitiSC-Medium"]
        .compactMap { NSFont(name: $0, size: fontSize) }
        .first ?? NSFont.boldSystemFont(ofSize: fontSize)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(srgbRed: 0.02, green: 0.10, blue: 0.22, alpha: 0.26)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.005)
    shadow.shadowBlurRadius = s * 0.010
    var attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white.withAlphaComponent(0.98)
    ]
    if !compact { attrs[.shadow] = shadow }
    let glyphs = ["节", "气"]
    let gap = fontSize * (compact ? 0.06 : 0.10)
    let sizes = glyphs.map { ($0 as NSString).size(withAttributes: attrs) }
    let totalWidth = sizes.reduce(0) { $0 + $1.width } + gap
    let capHeight = font.capHeight
    var x = body.midX - totalWidth / 2
    let y = body.midY - capHeight / 2 + s * 0.004
    for (i, g) in glyphs.enumerated() {
        (g as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
        x += sizes[i].width + gap
    }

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

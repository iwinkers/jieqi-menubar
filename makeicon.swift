import AppKit

let args = CommandLine.arguments
let outDir = URL(fileURLWithPath: args.last!)
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

// 图标：深蓝渐变底 + 宋体「节」，按 macOS 图标安全边距绘制
func makeIcon(pixels: CGFloat) -> NSImage {
    let size = NSSize(width: pixels, height: pixels)
    let image = NSImage(size: size)
    image.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext
    let full = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    let inset = pixels * 0.095
    let body = full.insetBy(dx: inset, dy: inset)
    let radius = body.width * 0.235
    let path = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let colors = [
        NSColor(srgbRed: 0.16, green: 0.26, blue: 0.40, alpha: 1).cgColor,
        NSColor(srgbRed: 0.29, green: 0.44, blue: 0.63, alpha: 1).cgColor
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: body.minX, y: body.maxY),
                           end: CGPoint(x: body.maxX, y: body.minY),
                           options: [])

    // 光晕
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.10).cgColor)
    ctx.fillEllipse(in: CGRect(x: body.minX - body.width * 0.2,
                               y: body.maxY - body.height * 0.45,
                               width: body.width * 1.1, height: body.height * 0.9))
    ctx.restoreGState()

    // 内高光描边
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.22).cgColor)
    ctx.setLineWidth(max(1, pixels * 0.006))
    ctx.strokePath()
    ctx.restoreGState()

    // 文字「节」
    let fontSize = body.width * 0.54
    let font = NSFont(name: "Songti SC Bold", size: fontSize) ?? NSFont(name: "STSong", size: fontSize) ?? NSFont.boldSystemFont(ofSize: fontSize)
    let text = "节" as NSString
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white.withAlphaComponent(0.96)
    ]
    let textSize = text.size(withAttributes: attrs)
    text.draw(at: NSPoint(x: (pixels - textSize.width) / 2,
                          y: (pixels - textSize.height) / 2 + pixels * 0.012),
              withAttributes: attrs)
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

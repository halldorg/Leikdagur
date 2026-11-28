import AppKit

// Renders the app icon: a green "pitch" squircle with the white soccerball glyph.
// Run with: swift Tools/generate_icon.swift <output-appiconset-dir>

let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Sources/Assets.xcassets/AppIcon.appiconset"

// filename -> pixel size
let targets: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

func renderIcon(size: Int) -> Data {
    let dim = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext

    // Rounded-rect (squircle-ish) clip filling the tile.
    let rect = CGRect(x: 0, y: 0, width: dim, height: dim)
    let radius = dim * 0.2237
    cg.saveGState()
    cg.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    cg.clip()

    // Diagonal green pitch gradient (lighter top-left → deeper bottom-right).
    let colors = [
        NSColor(srgbRed: 0.20, green: 0.64, blue: 0.33, alpha: 1).cgColor,
        NSColor(srgbRed: 0.07, green: 0.40, blue: 0.20, alpha: 1).cgColor,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: dim), end: CGPoint(x: dim, y: 0), options: [])

    // A soft top sheen for a little depth.
    let sheen = [
        NSColor(white: 1, alpha: 0.16).cgColor,
        NSColor(white: 1, alpha: 0).cgColor,
    ] as CFArray
    let sheenGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sheen, locations: [0, 1])!
    cg.drawLinearGradient(sheenGradient, start: CGPoint(x: 0, y: dim), end: CGPoint(x: 0, y: dim * 0.45), options: [])
    cg.restoreGState()

    // White soccerball glyph, centered, with a subtle drop shadow.
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: dim * 0.6, weight: .medium)
        .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
    if let symbol = NSImage(systemSymbolName: "soccerball", accessibilityDescription: nil)?
        .withSymbolConfiguration(symbolConfig) {
        symbol.isTemplate = false
        let w = symbol.size.width
        let h = symbol.size.height
        let drawRect = CGRect(x: (dim - w) / 2, y: (dim - h) / 2, width: w, height: h)
        cg.setShadow(offset: CGSize(width: 0, height: -dim * 0.012),
                     blur: dim * 0.03,
                     color: NSColor(white: 0, alpha: 0.28).cgColor)
        symbol.draw(in: drawRect)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
try? fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var cache: [Int: Data] = [:]
for (name, size) in targets {
    let data = cache[size] ?? renderIcon(size: size)
    cache[size] = data
    let path = (outDir as NSString).appendingPathComponent(name)
    try! data.write(to: URL(fileURLWithPath: path))
    print("wrote \(name) (\(size)px)")
}
print("done")

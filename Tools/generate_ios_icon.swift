import AppKit
import ImageIO
import UniformTypeIdentifiers

// Renders the iOS app icon: the same green "pitch" + white soccerball brand as the
// macOS icon, but FULL-BLEED and OPAQUE (no alpha, no rounded corners) — iOS requires
// a square, alpha-free 1024 icon and applies its own corner mask.
// Run with: swift Tools/generate_ios_icon.swift [output-appiconset-dir]

let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Sources-iOS/Assets.xcassets/AppIcon.appiconset"

let size = 1024

func renderIcon(size: Int) -> CGImage {
    let dim = CGFloat(size)
    // An OPAQUE 32-bit context (noneSkipLast = no alpha channel but a CG-supported
    // format), so the exported PNG carries no transparency — as iOS icons require.
    let cs = CGColorSpaceCreateDeviceRGB()
    let cg = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!

    // Diagonal green pitch gradient, edge to edge (no rounded clip — iOS masks corners).
    let colors = [
        NSColor(srgbRed: 0.20, green: 0.64, blue: 0.33, alpha: 1).cgColor,
        NSColor(srgbRed: 0.07, green: 0.40, blue: 0.20, alpha: 1).cgColor,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1])!
    cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: dim), end: CGPoint(x: dim, y: 0), options: [])

    // A soft top sheen for a little depth.
    let sheen = [
        NSColor(white: 1, alpha: 0.16).cgColor,
        NSColor(white: 1, alpha: 0).cgColor,
    ] as CFArray
    let sheenGradient = CGGradient(colorsSpace: cs, colors: sheen, locations: [0, 1])!
    cg.drawLinearGradient(sheenGradient, start: CGPoint(x: 0, y: dim), end: CGPoint(x: 0, y: dim * 0.45), options: [])

    // White soccerball glyph, centered, with a subtle drop shadow. Drawn through an
    // NSGraphicsContext that wraps the same CGContext so AppKit symbol rendering works.
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: dim * 0.6, weight: .medium)
        .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
    if let symbol = NSImage(systemSymbolName: "soccerball", accessibilityDescription: nil)?
        .withSymbolConfiguration(symbolConfig) {
        symbol.isTemplate = false
        let w = symbol.size.width
        let h = symbol.size.height
        let drawRect = CGRect(x: (dim - w) / 2, y: (dim - h) / 2, width: w, height: h)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
        cg.setShadow(offset: CGSize(width: 0, height: -dim * 0.012),
                     blur: dim * 0.03,
                     color: NSColor(white: 0, alpha: 0.28).cgColor)
        symbol.draw(in: drawRect)
        NSGraphicsContext.restoreGraphicsState()
    }

    return cg.makeImage()!
}

let fm = FileManager.default
try? fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)
let path = (outDir as NSString).appendingPathComponent("icon_1024.png")
let url = URL(fileURLWithPath: path) as CFURL
let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, renderIcon(size: size), nil)
CGImageDestinationFinalize(dest)
print("wrote \(path) (\(size)px)")

// Renders the Prefresh app icon. Compiled together with Sources/IconArt.swift (see build.sh),
// so the icon and the menu bar glyph share one geometry.
import AppKit

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func render(_ px: Int) -> Data {
    let S: CGFloat = 1024
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(px) / S, y: CGFloat(px) / S)
    ctx.interpolationQuality = .high
    func grad(_ colors: [CGColor], _ locs: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs)!
    }

    // Tile: macOS 27 grid (824 square, centred), continuous squircle like the system icons.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = IconArt.squircle(in: tile)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0, 0, 0, 0.30))
    ctx.addPath(shape); ctx.setFillColor(rgb(22, 27, 44)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    ctx.drawLinearGradient(grad([rgb(52, 62, 94), rgb(18, 22, 38)], [0, 1]),
                           start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.drawRadialGradient(grad([rgb(70, 160, 255, 0.50), rgb(70, 160, 255, 0)], [0, 1]),
                           startCenter: IconArt.center, startRadius: 0,
                           endCenter: IconArt.center, endRadius: 430, options: [])
    ctx.restoreGState()

    // Glass rim: bright at the top, fading down, like the system icons' edge light.
    ctx.saveGState()
    let rim = IconArt.squircle(in: tile.insetBy(dx: 3, dy: 3))
        .copy(strokingWithWidth: 6, lineCap: .round, lineJoin: .round, miterLimit: 1)
    ctx.addPath(rim); ctx.clip()
    ctx.drawLinearGradient(grad([rgb(255, 255, 255, 0.55), rgb(255, 255, 255, 0.08), rgb(255, 255, 255, 0.22)],
                                [0, 0.55, 1]),
                           start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    // Refresh ring
    let ring = IconArt.appRing()
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 28, color: rgb(80, 180, 255, 0.55))
    ctx.addPath(ring); ctx.setFillColor(rgb(60, 150, 255)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(ring); ctx.clip()
    ctx.drawLinearGradient(grad([rgb(120, 236, 255), rgb(44, 118, 255)], [0, 1]),
                           start: CGPoint(x: 300, y: 800), end: CGPoint(x: 740, y: 220), options: [])
    ctx.restoreGState()

    // Gear: fine teeth, light steel, soft drop shadow
    let gear = IconArt.appGear()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 16, color: rgb(0, 0, 0, 0.45))
    ctx.addPath(gear); ctx.setFillColor(rgb(225, 230, 240)); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(gear); ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(grad([rgb(255, 255, 255), rgb(214, 220, 232), rgb(160, 170, 190)], [0, 0.55, 1]),
                           start: CGPoint(x: 512, y: 700), end: CGPoint(x: 512, y: 324), options: [])
    ctx.restoreGState()

    let img = ctx.makeImage()!
    return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (base, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
    try! render(base * scale).write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}

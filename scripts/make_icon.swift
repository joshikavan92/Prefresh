// Renders the app icon: graphite squircle, white gear, blue refresh ring.
import AppKit
let out = CommandLine.arguments[1]
func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let rect = NSRect(x: inset, y: inset, width: s - 2*inset, height: s - 2*inset)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)
    let shadow = NSShadow(); shadow.shadowBlurRadius = s * 0.02; shadow.shadowOffset = .init(width: 0, height: -s*0.01)
    shadow.shadowColor = .black.withAlphaComponent(0.35); shadow.set()
    NSGradient(colors: [NSColor(calibratedRed: 0.46, green: 0.49, blue: 0.56, alpha: 1),
                        NSColor(calibratedRed: 0.17, green: 0.19, blue: 0.24, alpha: 1)])!.draw(in: path, angle: -90)
    NSShadow().set()
    func symbol(_ name: String, _ pt: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) {
        let cfg = NSImage.SymbolConfiguration(pointSize: pt, weight: weight)
            .applying(.init(paletteColors: [color]))
        let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(cfg)!
        let r = NSRect(x: (s - img.size.width)/2, y: (s - img.size.height)/2, width: img.size.width, height: img.size.height)
        img.draw(in: r)
    }
    symbol("arrow.trianglehead.2.clockwise", s * 0.48, .semibold, NSColor(calibratedRed: 0.35, green: 0.68, blue: 1, alpha: 1))
    symbol("gearshape.fill", s * 0.24, .regular, .white)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (base, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
    try! render(base*scale).write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}

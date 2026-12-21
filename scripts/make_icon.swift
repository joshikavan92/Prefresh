// Renders the Settings Refresh app icon with Core Graphics (no SF Symbols):
// midnight squircle, soft glow, brushed-steel gear, blue→cyan refresh ring with arrowhead.
import AppKit

let out = CommandLine.arguments[1]

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func gearPath(center c: CGPoint, outer R: CGFloat, root r: CGFloat, teeth n: Int) -> CGMutablePath {
    let p = CGMutablePath()
    let step = 2 * CGFloat.pi / CGFloat(n)
    let tipHalf = step * 0.20, baseHalf = step * 0.30
    for i in 0..<n {
        let a = CGFloat(i) * step - .pi / 2
        let pts = [(r, a - baseHalf - step * 0.0), (R, a - tipHalf), (R, a + tipHalf), (r, a + baseHalf)]
        for (j, (rad, ang)) in pts.enumerated() {
            let pt = CGPoint(x: c.x + rad * cos(ang), y: c.y + rad * sin(ang))
            if i == 0 && j == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        // root arc to next tooth
        p.addArc(center: c, radius: r, startAngle: a + baseHalf, endAngle: a + step - baseHalf, clockwise: false)
    }
    p.closeSubpath()
    return p
}

func render(_ px: Int) -> Data {
    let S: CGFloat = 1024
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(px) / S, y: CGFloat(px) / S)
    ctx.interpolationQuality = .high

    // Squircle tile (macOS grid: 824pt tile inside 1024 canvas)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0, 0, 0, 0.35))
    ctx.addPath(shape); ctx.setFillColor(rgb(20, 24, 38)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(44, 52, 78), rgb(16, 19, 32)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // glow behind the gear
    let glow = CGGradient(colorsSpace: cs, colors: [rgb(64, 156, 255, 0.55), rgb(64, 156, 255, 0)] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 500), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 500), endRadius: 420, options: [])
    // top sheen
    let sheen = CGGradient(colorsSpace: cs, colors: [rgb(255, 255, 255, 0.10), rgb(255, 255, 255, 0)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 620), options: [])
    ctx.restoreGState()

    // hairline edge
    ctx.addPath(CGPath(roundedRect: tile.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 184, cornerHeight: 184, transform: nil))
    ctx.setStrokeColor(rgb(255, 255, 255, 0.12)); ctx.setLineWidth(3); ctx.strokePath()

    let c = CGPoint(x: 512, y: 512)

    // Refresh ring: arc with round tail and a crisp arrowhead
    let ringR: CGFloat = 268, ringW: CGFloat = 58
    let start = CGFloat(110) * .pi / 180          // tail (upper left)
    let end = CGFloat(110 - 285) * .pi / 180      // runs clockwise ~285°
    let arc = CGMutablePath()
    arc.addArc(center: c, radius: ringR, startAngle: start, endAngle: end, clockwise: true)
    // butt-capped arc, round cap on the tail only
    let tailCap = CGPath(ellipseIn: CGRect(x: c.x + ringR * cos(start) - ringW / 2,
                                           y: c.y + ringR * sin(start) - ringW / 2, width: ringW, height: ringW),
                         transform: nil)
    let ringStroke = arc.copy(strokingWithWidth: ringW, lineCap: .butt, lineJoin: .round, miterLimit: 10).union(tailCap)

    // arrowhead at `end`, pointing clockwise (tangent direction)
    let tip = CGPoint(x: c.x + ringR * cos(end), y: c.y + ringR * sin(end))
    let tangent = CGPoint(x: sin(end), y: -cos(end))       // clockwise direction
    let normal = CGPoint(x: cos(end), y: sin(end))
    let headLen: CGFloat = 132, headHalf: CGFloat = 90
    let head = CGMutablePath()
    head.move(to: CGPoint(x: tip.x + tangent.x * headLen * 0.8, y: tip.y + tangent.y * headLen * 0.8))
    head.addLine(to: CGPoint(x: tip.x + normal.x * headHalf - tangent.x * headLen * 0.2,
                             y: tip.y + normal.y * headHalf - tangent.y * headLen * 0.2))
    head.addLine(to: CGPoint(x: tip.x - normal.x * headHalf - tangent.x * headLen * 0.2,
                             y: tip.y - normal.y * headHalf - tangent.y * headLen * 0.2))
    head.closeSubpath()

    let ring = ringStroke.union(head)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 30, color: rgb(80, 180, 255, 0.6))
    ctx.addPath(ring); ctx.setFillColor(rgb(60, 150, 255)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(ring); ctx.clip()
    let ringGrad = CGGradient(colorsSpace: cs, colors: [rgb(110, 232, 255), rgb(46, 120, 255)] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(ringGrad, start: CGPoint(x: 300, y: 800), end: CGPoint(x: 740, y: 220), options: [])
    ctx.restoreGState()

    // Gear
    let gear = gearPath(center: c, outer: 178, root: 140, teeth: 10)
    gear.addEllipse(in: CGRect(x: c.x - 62, y: c.y - 62, width: 124, height: 124))
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: rgb(0, 0, 0, 0.45))
    ctx.addPath(gear); ctx.setFillColor(rgb(220, 226, 236)); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(gear); ctx.clip(using: .evenOdd)
    let steel = CGGradient(colorsSpace: cs, colors: [rgb(255, 255, 255), rgb(206, 213, 226), rgb(150, 160, 180)] as CFArray,
                           locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(steel, start: CGPoint(x: 512, y: 700), end: CGPoint(x: 512, y: 330), options: [])
    ctx.restoreGState()
    // inner bevel ring
    ctx.addEllipse(in: CGRect(x: c.x - 104, y: c.y - 104, width: 208, height: 208))
    ctx.setStrokeColor(rgb(120, 132, 156, 0.55)); ctx.setLineWidth(6); ctx.strokePath()

    let img = ctx.makeImage()!
    return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!
}

try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (base, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
    try! render(base * scale).write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}

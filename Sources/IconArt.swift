import CoreGraphics
import Foundation

/// The Prefresh mark, shared by the app icon (scripts/make_icon.swift) and the menu bar glyph,
/// so every place the app appears uses the same geometry. Units: a 1024 canvas, centre (512, 512).
enum IconArt {
    static let center = CGPoint(x: 512, y: 512)

    /// macOS 26/27 app-icon squircle: continuous superellipse filling the 824pt grid tile.
    static func squircle(in rect: CGRect, exponent n: CGFloat = 4.3) -> CGPath {
        let p = CGMutablePath()
        let a = rect.width / 2, b = rect.height / 2
        let cx = rect.midX, cy = rect.midY
        let steps = 720
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let c = cos(t), s = sin(t)
            let x = cx + a * copysign(pow(abs(c), 2 / n), c)
            let y = cy + b * copysign(pow(abs(s), 2 / n), s)
            i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
        }
        p.closeSubpath()
        return p
    }

    /// Fine-toothed gear ring with rounded teeth and a hub, holes cut out (even-odd).
    static func gear(center c: CGPoint = center, outer R: CGFloat, root r: CGFloat, ringInner: CGFloat,
                     hub: CGFloat, hubHole: CGFloat, teeth n: Int) -> CGPath {
        let p = CGMutablePath()
        let step = 2 * CGFloat.pi / CGFloat(n)
        let tip = step * 0.17, base = step * 0.27
        for i in 0..<n {
            let a = CGFloat(i) * step + .pi / 2
            let pts: [(CGFloat, CGFloat)] = [(r, a - base), (R, a - tip), (R, a + tip), (r, a + base)]
            for (j, (rad, ang)) in pts.enumerated() {
                let pt = CGPoint(x: c.x + rad * cos(ang), y: c.y + rad * sin(ang))
                (i == 0 && j == 0) ? p.move(to: pt) : p.addLine(to: pt)
            }
            p.addArc(center: c, radius: r, startAngle: a + base, endAngle: a + step - base, clockwise: false)
        }
        p.closeSubpath()
        for radius in [ringInner, hub, hubHole] where radius > 0 {
            p.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
        }
        return p
    }

    /// Clockwise refresh arc (≈285°) with a round tail and a crisp arrowhead, as one filled shape.
    static func ring(center c: CGPoint = center, radius: CGFloat, width w: CGFloat,
                     headLength: CGFloat, headHalfWidth: CGFloat) -> CGPath {
        let start = CGFloat(110) * .pi / 180
        let end = CGFloat(110 - 285) * .pi / 180
        let arc = CGMutablePath()
        arc.addArc(center: c, radius: radius, startAngle: start, endAngle: end, clockwise: true)
        let tail = CGPath(ellipseIn: CGRect(x: c.x + radius * cos(start) - w / 2,
                                            y: c.y + radius * sin(start) - w / 2, width: w, height: w), transform: nil)
        let body = arc.copy(strokingWithWidth: w, lineCap: .butt, lineJoin: .round, miterLimit: 10).union(tail)

        let tip = CGPoint(x: c.x + radius * cos(end), y: c.y + radius * sin(end))
        let tangent = CGPoint(x: sin(end), y: -cos(end))
        let normal = CGPoint(x: cos(end), y: sin(end))
        let head = CGMutablePath()
        head.move(to: CGPoint(x: tip.x + tangent.x * headLength * 0.8, y: tip.y + tangent.y * headLength * 0.8))
        head.addLine(to: CGPoint(x: tip.x + normal.x * headHalfWidth - tangent.x * headLength * 0.2,
                                 y: tip.y + normal.y * headHalfWidth - tangent.y * headLength * 0.2))
        head.addLine(to: CGPoint(x: tip.x - normal.x * headHalfWidth - tangent.x * headLength * 0.2,
                                 y: tip.y - normal.y * headHalfWidth - tangent.y * headLength * 0.2))
        head.closeSubpath()
        return body.union(head)
    }

    // Proportions used everywhere (1024 canvas).
    static func appRing() -> CGPath { ring(radius: 272, width: 54, headLength: 128, headHalfWidth: 86) }
    static func appGear() -> CGPath {
        gear(outer: 186, root: 162, ringInner: 120, hub: 66, hubHole: 26, teeth: 18)
    }

    /// Menu bar glyph: same mark, heavier strokes so it reads at 18pt.
    static func glyphRing() -> CGPath { ring(radius: 340, width: 92, headLength: 196, headHalfWidth: 128) }
    static func glyphGear() -> CGPath {
        gear(outer: 214, root: 172, ringInner: 84, hub: 0, hubHole: 0, teeth: 10)
    }
}

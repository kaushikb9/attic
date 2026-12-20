import CoreGraphics
import Foundation

/// The demo library's pictures: small illustrated scenes drawn in code, lit
/// from the upper right. Units are fractions of the frame, origin bottom-left.
struct Painter {
    let ctx: CGContext
    let w: Double, h: Double
    var dx = 0.0

    init(w: Int, h: Int, shift: Double) {
        ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        self.w = Double(w); self.h = Double(h); dx = shift
    }

    static func hex(_ v: UInt32, _ a: Double = 1) -> CGColor {
        CGColor(srgbRed: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255, alpha: a)
    }

    func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: (x + dx) * w, y: y * h) }

    /// Vertical bands of colour, bottom to top, across the whole width.
    func bands(_ y0: Double, _ y1: Double, _ colors: [UInt32]) {
        let g = CGGradient(colorsSpace: nil, colors: colors.map { Self.hex($0) } as CFArray, locations: nil)!
        ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: y0 * h, width: w, height: (y1 - y0) * h + 1))
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0 * h), end: CGPoint(x: 0, y: y1 * h), options: [])
        ctx.restoreGState()
    }

    func glow(_ x: Double, _ y: Double, _ r: Double, _ c: UInt32, _ a: Double) {
        let g = CGGradient(colorsSpace: nil, colors: [Self.hex(c, a), Self.hex(c, 0)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: pt(x, y), startRadius: 0, endCenter: pt(x, y), endRadius: r * w, options: [])
    }

    /// Circle or oval; `r` and `ry` are fractions of the width, so circles stay round.
    func dot(_ x: Double, _ y: Double, _ r: Double, _ c: UInt32, ry: Double? = nil, a: Double = 1) {
        let c0 = pt(x, y), ry = ry ?? r
        ctx.setFillColor(Self.hex(c, a))
        ctx.fillEllipse(in: CGRect(x: c0.x - r * w, y: c0.y - ry * w, width: 2 * r * w, height: 2 * ry * w))
    }

    func box(_ x: Double, _ y: Double, _ bw: Double, _ bh: Double, _ c: UInt32, a: Double = 1) {
        let o = pt(x, y)
        ctx.setFillColor(Self.hex(c, a)); ctx.fill(CGRect(x: o.x, y: o.y, width: bw * w, height: bh * h))
    }

    /// A filled smooth ridge through the points, down to the bottom edge.
    func ridge(_ ys: [Double], _ c: UInt32, sharp: Bool = false, from x0: Double = -0.1, to x1: Double = 1.1) {
        let p = CGMutablePath(), step = (x1 - x0) / Double(ys.count - 1)
        p.move(to: pt(x0, -0.1)); p.addLine(to: pt(x0, ys[0]))
        for i in 1..<ys.count {
            let a = pt(x0 + step * Double(i - 1), ys[i - 1]), b = pt(x0 + step * Double(i), ys[i])
            if sharp { p.addLine(to: b) } else {
                let m = (a.x + b.x) / 2
                p.addCurve(to: b, control1: CGPoint(x: m, y: a.y), control2: CGPoint(x: m, y: b.y))
            }
        }
        p.addLine(to: pt(x1, -0.1)); p.closeSubpath()
        ctx.addPath(p); ctx.setFillColor(Self.hex(c)); ctx.fillPath()
    }

    func curve(_ a: (Double, Double), _ c: (Double, Double), _ b: (Double, Double), _ color: UInt32, _ width: Double, alpha: Double = 1) {
        ctx.setStrokeColor(Self.hex(color, alpha)); ctx.setLineWidth(width * w); ctx.setLineCap(.round)
        ctx.move(to: pt(a.0, a.1)); ctx.addQuadCurve(to: pt(b.0, b.1), control: pt(c.0, c.1)); ctx.strokePath()
    }

    func cloud(_ x: Double, _ y: Double, _ s: Double, _ a: Double = 0.9) {
        for (ox, oy, r) in [(-0.9, 0.0, 0.5), (-0.2, 0.35, 0.75), (0.65, 0.1, 0.55)] {
            dot(x + ox * s, y + oy * s * 0.5, r * s, 0xFFFFFF, ry: r * s * 0.62, a: a)
        }
    }

    // MARK: people and animals

    enum Eyes { case open, shut, away }
    struct Person { var skin: UInt32; var hair: UInt32; var shirt: UInt32; var long = false }
    static let mia = Person(skin: 0xE9A97F, hair: 0x3B2317, shirt: 0xE4572E, long: true)
    static let sam = Person(skin: 0xB9774F, hair: 0x1E1512, shirt: 0x2A6F97)

    /// Head and shoulders. `r` is the head's radius as a fraction of the width.
    func portrait(_ p: Person, _ x: Double, _ y: Double, _ r: Double, eyes: Eyes, smile: Double = 1) {
        let k = w / h  // keeps vertical offsets in proportion to r
        if p.long {
            dot(x, y - r * 0.15 * k, r * 1.22, p.hair, ry: r * 1.4)
            box(x - r * 1.18, y - r * 1.75 * k, r * 2.36, r * 1.6 * k, p.hair)
        }
        dot(x, y - r * 2.75 * k, r * 1.95, p.shirt, ry: r * 1.5)
        box(x - r * 1.95, y - r * 6 * k, r * 3.9, r * 3.25 * k, p.shirt)
        box(x - r * 0.36, y - r * 1.6 * k, r * 0.72, r * 0.9 * k, p.skin)
        dot(x, y - r * 1.5 * k, r * 0.5, p.skin, ry: r * 0.3)
        box(x - r * 0.36, y - r * 1.12 * k, r * 0.72, r * 0.2 * k, 0x5A2A18, a: 0.22)
        dot(x, y, r, p.skin, ry: r * 1.12)
        dot(x + r * 0.35, y + r * 0.1 * k, r * 0.6, 0xFFE9CF, ry: r * 0.85, a: 0.16)
        // Hair: a cap over the crown.
        ctx.saveGState()
        ctx.clip(to: CGRect(x: (x + dx - r * 1.3) * w, y: (y + r * 0.42 * k) * h, width: r * 2.6 * w, height: r * 1.2 * w))
        dot(x, y + r * 0.1 * k, r * 1.08, p.hair, ry: r * 1.16)
        ctx.restoreGState()
        dot(x - r * 0.45, y + r * 0.5 * k, r * 0.52, p.hair, ry: r * 0.3)
        let look = eyes == .away ? r * 0.16 : 0
        for side in [-1.0, 1.0] {
            let ex = x + side * r * 0.4, ey = y + r * 0.02 * k
            if eyes == .shut {
                curve((ex - r * 0.17, ey), (ex, ey - r * 0.16 * k), (ex + r * 0.17, ey), 0x2A1610, r * 0.07)
            } else {
                if eyes == .away { dot(ex, ey, r * 0.15, 0xFFFFFF, ry: r * 0.1) }
                dot(ex + look * 0.5, ey, r * 0.085, 0x2A1610, ry: eyes == .away ? r * 0.085 : r * 0.11)
                dot(ex + look * 0.5 + r * 0.025, ey + r * 0.05 * k, r * 0.028, 0xFFFFFF)
            }
            curve((ex - r * 0.18, ey + r * 0.28 * k), (ex, ey + r * 0.36 * k), (ex + r * 0.18, ey + r * 0.28 * k), p.hair, r * 0.06)
            dot(x + side * r * 0.6, y - r * 0.34 * k, r * 0.17, 0xE4572E, ry: r * 0.11, a: 0.22)
        }
        curve((x, y - r * 0.08 * k), (x + r * 0.1, y - r * 0.24 * k), (x - r * 0.02, y - r * 0.26 * k), 0x5A2A18, r * 0.045, alpha: 0.5)
        if smile > 0.8 {
            let m = CGMutablePath()
            m.move(to: pt(x - r * 0.36, y - r * 0.42 * k))
            m.addQuadCurve(to: pt(x + r * 0.36, y - r * 0.42 * k), control: pt(x, y - r * 0.5 * k))
            m.addQuadCurve(to: pt(x - r * 0.36, y - r * 0.42 * k), control: pt(x, y - r * 1.05 * k))
            ctx.addPath(m); ctx.setFillColor(Self.hex(0xFFFFFF)); ctx.fillPath()
        } else {
            curve((x - r * 0.26, y - r * 0.52 * k), (x, y - r * (0.52 + 0.2 * smile) * k), (x + r * 0.26, y - r * 0.52 * k), 0x7A3322, r * 0.06)
        }
    }

    /// A small standing figure, for scenes seen from afar. `s` is the height.
    func figure(_ x: Double, _ y: Double, _ s: Double, _ p: Person) {
        let u = s * h / w
        dot(x + u * 0.16, y, u * 0.24, 0x000000, ry: u * 0.035, a: 0.16)
        box(x - u * 0.09, y, u * 0.075, s * 0.4, 0x2B3A4A); box(x + u * 0.02, y, u * 0.075, s * 0.4, 0x2B3A4A)
        let b = CGRect(x: (x + dx - u * 0.13) * w, y: (y + s * 0.36) * h, width: u * 0.26 * w, height: s * 0.4 * h)
        ctx.addPath(CGPath(roundedRect: b, cornerWidth: u * 0.07 * w, cornerHeight: u * 0.07 * w, transform: nil))
        ctx.setFillColor(Self.hex(p.shirt)); ctx.fillPath()
        dot(x, y + s * 0.87, u * 0.1, p.skin, ry: u * 0.115)
        dot(x - u * 0.01, y + s * 0.92, u * 0.11, p.hair, ry: u * 0.075)
    }

    func dog(_ x: Double, _ y: Double, _ r: Double, eyes: Eyes) {
        let k = w / h, coat: UInt32 = 0xD99A4E, dark: UInt32 = 0xA9692C
        let look = eyes == .away ? r * 0.2 : 0
        dot(x, y - r * 1.9 * k, r * 1.15, coat, ry: r * 1.5); dot(x, y - r * 1.75 * k, r * 0.62, 0xF8E6CB, ry: r * 1.1)
        dot(x, y, r, coat, ry: r * 0.95)
        dot(x - r * 0.95, y - r * 0.1 * k, r * 0.34, dark, ry: r * 0.72); dot(x + r * 0.95, y - r * 0.1 * k, r * 0.34, dark, ry: r * 0.72)
        dot(x + look, y - r * 0.32 * k, r * 0.52, 0xF8E6CB, ry: r * 0.44)
        box(x - r * 0.1, y + r * 0.1 * k, r * 0.2, r * 0.72 * k, 0xF8E6CB)
        for side in [-1.0, 1.0] {
            let ex = x + side * r * 0.4 + look * 0.6
            if eyes == .shut { curve((ex - r * 0.13, y + r * 0.14 * k), (ex, y + r * 0.04 * k), (ex + r * 0.13, y + r * 0.14 * k), 0x2A1610, r * 0.07) }
            else { dot(ex, y + r * 0.14 * k, r * 0.13, 0x2A1610); dot(ex + r * 0.04, y + r * 0.19 * k, r * 0.04, 0xFFFFFF) }
        }
        dot(x + look, y - r * 0.72 * k, r * 0.17, 0xE8697A, ry: r * 0.28)
        dot(x + look, y - r * 0.2 * k, r * 0.17, 0x2A1610, ry: r * 0.12)
        curve((x + look - r * 0.26, y - r * 0.48 * k), (x + look, y - r * 0.66 * k), (x + look + r * 0.26, y - r * 0.48 * k), 0x2A1610, r * 0.05)
    }

    // MARK: places

    func beach(_ rng: inout SplitMix, horizon y: Double = 0.46) {
        bands(y, 1, [0xCDEBF2, 0x7CC6E6, 0x3E9BD0])
        glow(0.82, 0.84, 0.34, 0xFFF3C4, 0.95); dot(0.82, 0.84, 0.05, 0xFFF8DC)
        for _ in 0..<2 { cloud(0.1 + rng.unit() * 0.55, y + 0.22 + rng.unit() * 0.2, 0.06 + rng.unit() * 0.04) }
        ridge([y + 0.02, y + 0.09, y + 0.04, y + 0.005], 0x6FA7A0, from: -0.1, to: 0.45)
        bands(y - 0.2, y, [0x46B8C0, 0x1F86A8, 0x14688F])
        for i in 0..<5 {
            let x = rng.unit() * 0.8, yy = y - 0.02 - Double(i) * 0.032
            curve((x, yy), (x + 0.06, yy + 0.006), (x + 0.12 + rng.unit() * 0.1, yy), 0xFFFFFF, 0.0035, alpha: 0.55)
        }
        ridge([y - 0.17, y - 0.2, y - 0.165, y - 0.195, y - 0.17], 0xFFFFFF)
        ridge([y - 0.185, y - 0.215, y - 0.18, y - 0.21, y - 0.185], 0xE9CF9E)
        ridge([y - 0.26, y - 0.24, y - 0.3, y - 0.27], 0xF2DDB2)
    }

    func parasol(_ x: Double, _ y: Double, _ s: Double, _ c: UInt32) {
        let k = w / h
        dot(x + s * 0.5, y, s * 1.1, 0x8A6A3A, ry: s * 0.13, a: 0.3)
        curve((x, y), (x + s * 0.03, y + s * k), (x + s * 0.1, y + s * 1.9 * k), 0xFFF7E8, s * 0.07)
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: (y + s * 1.5 * k) * h, width: w, height: h))
        dot(x + s * 0.1, y + s * 1.5 * k, s * 1.15, c, ry: s * 0.75)
        dot(x + s * 0.1, y + s * 1.5 * k, s * 0.62, 0xFFF7E8, ry: s * 0.75); dot(x + s * 0.1, y + s * 1.5 * k, s * 0.22, c, ry: s * 0.75)
        ctx.restoreGState()
    }

    func sunset(_ rng: inout SplitMix) {
        bands(0.4, 1, [0xFFC46B, 0xF98A5B, 0xC95B7C, 0x6A4A8C, 0x3A3A72])
        glow(0.5, 0.46, 0.5, 0xFFE9A8, 0.9); dot(0.5, 0.46, 0.085, 0xFFF4D0)
        for i in 0..<4 { let x = rng.unit() * 0.7; curve((x, 0.64 + Double(i) * 0.07), (x + 0.15, 0.66 + Double(i) * 0.07), (x + 0.3, 0.64 + Double(i) * 0.07), 0xFFD9B0, 0.012, alpha: 0.45) }
        bands(0, 0.4, [0x2A2A55, 0x5B4272, 0xC56A6E])
        ridge([0.4, 0.47, 0.43, 0.4], 0x4A3A66, from: -0.1, to: 0.36); ridge([0.4, 0.42, 0.46, 0.44], 0x4A3A66, from: 0.7, to: 1.1)
        bands(0, 0.4, [0x2A2A55, 0x5B4272, 0xC56A6E])
        for i in 0..<9 {
            let s = 0.1 - Double(i) * 0.006 + rng.unit() * 0.05, yy = 0.385 - Double(i) * 0.04
            curve((0.5 - s, yy), (0.5, yy + 0.004), (0.5 + s, yy), 0xFFE2A0, 0.008, alpha: 0.85 - Double(i) * 0.07)
        }
    }

    func mountains(_ rng: inout SplitMix) {
        bands(0.3, 1, [0xFCE3C8, 0xB9D8EA, 0x6FAEDB]); glow(0.8, 0.8, 0.4, 0xFFF6D8, 0.8)
        cloud(0.2 + rng.unit() * 0.4, 0.86, 0.06)
        let j = { (a: Double, r: inout SplitMix) in a + (r.unit() - 0.5) * 0.08 }
        ridge([0.5, j(0.66, &rng), 0.54, j(0.7, &rng), 0.56, j(0.64, &rng), 0.5], 0xA9BFD4, sharp: true)
        // One big peak with snow and a shaded side.
        let px = 0.42 + rng.unit() * 0.16, py = 0.82
        for (pts, c) in [([(px, py), (px - 0.42, 0.28), (px + 0.46, 0.28)], 0x5F7F9E as UInt32), ([(px, py), (px + 0.03, 0.55), (px - 0.06, 0.28), (px + 0.46, 0.28)], 0x7E9DB8),
                         ([(px, py), (px - 0.115, 0.67), (px - 0.06, 0.69), (px - 0.02, 0.64), (px + 0.03, 0.69), (px + 0.07, 0.65), (px + 0.125, 0.67)], 0xFFFFFF)] {
            let p = CGMutablePath(); p.addLines(between: pts.map { pt($0.0, $0.1) }); p.closeSubpath()
            ctx.addPath(p); ctx.setFillColor(Self.hex(c)); ctx.fillPath()
        }
        ridge([0.36, j(0.42, &rng), 0.34, j(0.43, &rng), 0.37], 0x4C7F70)
        for i in 0..<16 { pine(Double(i) / 15 + rng.unit() * 0.03, 0.22 + rng.unit() * 0.06, 0.1 + rng.unit() * 0.05, 0x2F5F52) }
        ridge([0.2, 0.26, 0.2, 0.17], 0x7FB069); ridge([0.1, 0.12, 0.17, 0.12], 0x5E9550)
    }

    func pine(_ x: Double, _ y: Double, _ s: Double, _ c: UInt32) {
        let u = s * h / w * 0.28
        for i in 0..<3 {
            let p = CGMutablePath(), yy = y + s * 0.26 * Double(i), q = u * (1 - 0.22 * Double(i))
            p.addLines(between: [pt(x - q, yy), pt(x + q, yy), pt(x, yy + s * 0.5)]); p.closeSubpath()
            ctx.addPath(p); ctx.setFillColor(Self.hex(c)); ctx.fillPath()
        }
    }

    func city(_ rng: inout SplitMix) {
        bands(0, 1, [0xF7A072, 0xC5658A, 0x5A4A93, 0x232A5C]); dot(0.76, 0.82, 0.04, 0xFFF3D6); glow(0.76, 0.82, 0.16, 0xFFF3D6, 0.4)
        for _ in 0..<22 { dot(rng.unit(), 0.72 + rng.unit() * 0.28, 0.0018, 0xFFFFFF, a: 0.8) }
        for (n, lo, hi, c, lit) in [(11, 0.3, 0.3, 0x6B4F8E as UInt32, 0.0), (8, 0.16, 0.42, 0x2B2A55, 1.0)] {
            for i in -1...n {
                let bw = 1 / Double(n) * (0.82 + rng.unit() * 0.2), bh = lo + rng.unit() * hi, x = Double(i) / Double(n)
                box(x, 0, bw, bh, c)
                if rng.unit() > 0.6 { box(x + bw * 0.47, bh, 0.006, 0.07, c) }
                if lit > 0 {
                    box(x + bw * 0.86, 0, bw * 0.14, bh, 0x45407A)
                    for r in 0..<Int(bh / 0.045) { for q in 0..<4 where rng.unit() > 0.45 {
                        box(x + bw * (0.1 + 0.18 * Double(q)), 0.03 + Double(r) * 0.045, bw * 0.1, 0.02, 0xFFD37A, a: 0.95)
                    } }
                }
            }
        }
    }

    func lunch() {
        bands(0, 1, [0xD9B38C, 0xE7C9A5])
        for i in 0..<6 { box(-0.2, Double(i) / 6, 1.4, 0.006, 0xB98F66, a: 0.5) }
        let c = (x: 0.5, y: 0.5)
        dot(c.x - 0.02, c.y - 0.025, 0.37, 0x6B4526, a: 0.25); dot(c.x, c.y, 0.36, 0xFBFAF6); dot(c.x, c.y, 0.29, 0xEFEBE2)
        dot(c.x, c.y, 0.255, 0xF3C75F)
        for i in 0..<26 {  // pasta
            let a = Double(i) * 2.4, r = 0.03 + 0.0075 * Double(i)
            curve((c.x + cos(a) * r - 0.05, c.y + sin(a) * r), (c.x + cos(a) * r, c.y + sin(a) * r + 0.05), (c.x + cos(a) * r + 0.06, c.y + sin(a) * r), i % 2 == 0 ? 0xFFE08A : 0xE5AE3F, 0.014)
        }
        for (x, y) in [(-0.1, 0.1), (0.12, 0.07), (0.02, -0.13), (-0.15, -0.06)] { dot(c.x + x, c.y + y, 0.05, 0xD6402B); dot(c.x + x + 0.014, c.y + y + 0.014, 0.018, 0xFF8E74, a: 0.8) }
        for (x, y) in [(0.02, 0.02), (0.07, 0.06), (-0.03, 0.06)] { dot(c.x + x, c.y + y, 0.05, 0x3F8F4A, ry: 0.027); curve((c.x + x - 0.04, c.y + y), (c.x + x, c.y + y + 0.004), (c.x + x + 0.04, c.y + y), 0x9CCB8B, 0.004) }
        dot(0.9, 0.86, 0.12, 0xFFFFFF, a: 0.5); dot(0.9, 0.86, 0.1, 0xF2A93B, a: 0.85); dot(0.88, 0.88, 0.04, 0xFFF0C2, a: 0.7)
    }

    func park(_ rng: inout SplitMix) {
        bands(0.3, 1, [0xE4F2DA, 0xA9D8E6, 0x79BFE2]); glow(0.85, 0.9, 0.4, 0xFFF6D0, 0.8); cloud(0.15 + rng.unit() * 0.5, 0.84, 0.06)
        ridge([0.42, 0.5, 0.45, 0.52, 0.44], 0x9CCB8B)
        for _ in 0..<4 {
            let x = rng.unit(), y = 0.36 + rng.unit() * 0.06, r = 0.07 + rng.unit() * 0.045, k = w / h
            let leaf: UInt32 = [0x4F9D5B, 0x6FB25E, 0xE9A63B, 0x3F8A5A][Int(rng.unit() * 4)]
            box(x - r * 0.1, y, r * 0.2, r * 1.3 * k, 0x7A5236); dot(x, y + r * 1.9 * k, r, leaf, ry: r * 1.1); dot(x + r * 0.3, y + r * 2.1 * k, r * 0.55, 0xFFF3B0, a: 0.18)
        }
        ridge([0.38, 0.34, 0.4, 0.35], 0x7DBB62); ridge([0.2, 0.26, 0.18, 0.24], 0x5FA552)
        for _ in 0..<14 { dot(rng.unit(), rng.unit() * 0.18, 0.006, [0xFFFFFF, 0xFFD84D, 0xF28FA5][Int(rng.unit() * 3)]) }
    }
}

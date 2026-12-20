import AppKit
import ApplicationServices
import ImageIO

// Demo GIFs of the real app on the demo library. The walk presses real
// buttons; the pointer is drawn on afterwards, so nobody's mouse is taken.
// Written by hand because ImageIO stores every frame whole: here a frame is
// only the rectangle that changed, which makes the files about 10x smaller.

struct Pixels {
    let w: Int, h: Int
    var p: [UInt32]  // 0xRRGGBB

    init(_ img: CGImage, width: Int, corners: CGColor) {
        w = width; h = Int((Double(img.height) * Double(width) / Double(img.width)).rounded())
        var buf = [UInt32](repeating: 0, count: w * h)
        let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.interpolationQuality = .high
        ctx.setFillColor(corners); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        p = buf.map { $0 & 0xFFFFFF }
    }

    /// With the pointer's tip at (x, y), pressed or not.
    func pointer(_ x: Double, _ y: Double, pressed: Bool) -> Pixels {
        var out = self
        let s = 1.5 * Double(w) / 1280 * (pressed ? 0.88 : 1)
        let shape: [(Double, Double)] = [(0, 0), (0, 17), (4, 13.2), (6.6, 19.4), (9.4, 18.2), (6.9, 12.2), (12.2, 12.2)]
        let path = CGMutablePath()
        path.addLines(between: shape.map { CGPoint(x: x + $0.0 * s, y: Double(h) - (y + $0.1 * s)) }); path.closeSubpath()
        out.p.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            if pressed {
                let r = 15 * s
                ctx.setFillColor(CGColor(gray: 0.5, alpha: 0.45))
                ctx.fillEllipse(in: CGRect(x: x - r, y: Double(h) - y - r, width: 2 * r, height: 2 * r))
            }
            ctx.addPath(path); ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fillPath()
            ctx.addPath(path); ctx.setStrokeColor(CGColor(gray: 1, alpha: 1)); ctx.setLineWidth(1.6 * s); ctx.strokePath()
        }
        out.p = out.p.map { $0 & 0xFFFFFF }
        return out
    }
}

/// 256 colours for one screen, by median cut on 5-bit colours.
struct Palette {
    var colours: [UInt32] = []
    private var near: [UInt32: UInt8] = [:]

    init(_ px: Pixels) {
        var counts: [UInt32: Int] = [:]
        for c in px.p { counts[(c >> 3) & 0x1F1F1F, default: 0] += 1 }
        var boxes: [[(UInt32, Int)]] = [counts.map { ($0.key, $0.value) }]
        func ch(_ c: UInt32, _ s: UInt32) -> Int { Int((c >> s) & 0xFF) }
        func spread(_ b: [(UInt32, Int)]) -> (UInt32, Int) {
            ([16, 8, 0] as [UInt32]).map { s in let v = b.map { ch($0.0, s) }; return (s, v.max()! - v.min()!) }.max { $0.1 < $1.1 }!
        }
        var scores = [Double.infinity]
        while boxes.count < 252, let i = scores.indices.max(by: { scores[$0] < scores[$1] }), scores[i] > 0 {
            let (s, _) = spread(boxes[i])
            let b = boxes[i].sorted { ch($0.0, s) < ch($1.0, s) }
            let half = b.reduce(0) { $0 + $1.1 } / 2
            var run = 0, cut = 1
            for (k, e) in b.enumerated() { run += e.1; if run >= half { cut = min(max(k, 1), b.count - 1); break } }
            boxes[i] = Array(b[..<cut]); boxes.append(Array(b[cut...])); scores.append(0)
            for k in [i, boxes.count - 1] {
                scores[k] = boxes[k].count < 2 ? 0 : Double(spread(boxes[k]).1) * pow(Double(boxes[k].reduce(0) { $0 + $1.1 }), 0.4)
            }
        }
        // Each box's commonest real colour, so flat areas (the page, the buttons) stay exact.
        var full: [UInt32: [UInt32: Int]] = [:]
        for c in px.p { full[(c >> 3) & 0x1F1F1F, default: [:]][c, default: 0] += 1 }
        colours = boxes.map { b in b.flatMap { full[$0.0]! }.max { $0.value < $1.value }!.key } + [0x000000, 0xFFFFFF, 0x808080]
    }

    mutating func index(_ c: UInt32) -> UInt8 {
        if let i = near[c] { return i }
        var best = Int.max, at = 0
        for (i, k) in colours.enumerated() {
            let r = Int(c >> 16) - Int(k >> 16), g = Int((c >> 8) & 0xFF) - Int((k >> 8) & 0xFF), b = Int(c & 0xFF) - Int(k & 0xFF)
            let d = 2 * r * r + 4 * g * g + 3 * b * b
            if d < best { best = d; at = i }
        }
        near[c] = UInt8(at)
        return UInt8(at)
    }
}

final class Gif {
    private var out = Data(), palette: Palette?, last: Pixels?
    private var pending: (data: Data, cs: Int)?  // the newest frame, whose time can still grow

    init(_ w: Int, _ h: Int) {
        out.append(contentsOf: Array("GIF89a".utf8)); word(w); word(h); out.append(contentsOf: [0x70, 0, 0])
        out.append(contentsOf: [0x21, 0xFF, 11] + Array("NETSCAPE2.0".utf8) + [3, 1, 0, 0, 0])
    }

    private func word(_ n: Int) { out.append(contentsOf: [UInt8(n & 0xFF), UInt8(n >> 8)]) }

    /// `fresh`: a new screen, which gets its own colours.
    func add(_ px: Pixels, seconds: Double, fresh: Bool) {
        let cs = Int((seconds * 100).rounded())
        var x0 = 0, y0 = 0, x1 = px.w - 1, y1 = px.h - 1
        if fresh || palette == nil { palette = Palette(px) } else if let last {
            x0 = px.w; y0 = px.h; x1 = -1; y1 = -1
            for y in 0..<px.h { for x in 0..<px.w where px.p[y * px.w + x] != last.p[y * px.w + x] {
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            } }
            if x1 < 0 { pending?.cs += cs; return }
        }
        flush()
        var bytes: [UInt8] = []
        for y in y0...y1 { for x in x0...x1 { bytes.append(palette!.index(px.p[y * px.w + x])) } }
        var d = Data([0x2C])
        for n in [x0, y0, x1 - x0 + 1, y1 - y0 + 1] { d.append(contentsOf: [UInt8(n & 0xFF), UInt8(n >> 8)]) }
        d.append(0x87)  // its own 256 colours
        for i in 0..<256 { let c = i < palette!.colours.count ? palette!.colours[i] : 0; d.append(contentsOf: [UInt8(c >> 16), UInt8((c >> 8) & 0xFF), UInt8(c & 0xFF)]) }
        d.append(8); d.append(lzw(bytes))
        pending = (d, cs); last = px
    }

    private func flush() {
        guard let f = pending else { return }
        out.append(contentsOf: [0x21, 0xF9, 4, 0x04]); word(f.cs); out.append(contentsOf: [0, 0]); out.append(f.data)
        pending = nil
    }

    func finish() -> Data { flush(); out.append(0x3B); return out }

    private func lzw(_ px: [UInt8]) -> Data {
        var codes = Data(), acc = 0, bits = 0, size = 9, next = 258
        var table: [Int: Int] = [:]
        func put(_ c: Int) { acc |= c << bits; bits += size; while bits >= 8 { codes.append(UInt8(acc & 0xFF)); acc >>= 8; bits -= 8 } }
        put(256)
        var cur = Int(px[0])
        for b in px.dropFirst() {
            let key = cur << 8 | Int(b)
            if let c = table[key] { cur = c; continue }
            put(cur)
            if next < 4096 {
                table[key] = next; next += 1
                if next > 1 << size, size < 12 { size += 1 }
            } else { put(256); table.removeAll(keepingCapacity: true); size = 9; next = 258 }
            cur = Int(b)
        }
        put(cur); put(257); if bits > 0 { codes.append(UInt8(acc & 0xFF)) }
        var d = Data()
        for i in stride(from: 0, to: codes.count, by: 255) { let c = codes[i..<min(i + 255, codes.count)]; d.append(UInt8(c.count)); d.append(c) }
        d.append(0)
        return d
    }
}

/// Films a walk: a still of every screen, with the pointer gliding between presses.
final class Film {
    let walk: Walk, gif: Gif, width: Int
    private var screen: Pixels, at: (Double, Double)
    private let window: CGRect, number: Int

    init(_ walk: Walk, width: Int) throws {
        self.walk = walk; self.width = width
        let mine = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).first {
            $0[kCGWindowOwnerPID as String] as? Int32 == walk.app.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0
        }
        guard let mine, let n = mine[kCGWindowNumber as String] as? Int,
              let b = CGRect(dictionaryRepresentation: mine[kCGWindowBounds as String] as! CFDictionary) else { throw Failure(description: "no window to film") }
        number = n; window = b
        screen = try Film.still(n, width)
        gif = Gif(screen.w, screen.h)
        at = (Double(screen.w) * 0.62, Double(screen.h) * 0.8)
        gif.add(screen.pointer(at.0, at.1, pressed: false), seconds: 1.4, fresh: true)
    }

    /// Behind the window's round corners: GitHub's page, light or dark.
    nonisolated(unsafe) static var corners = CGColor(gray: 1, alpha: 1)

    static func still(_ number: Int, _ width: Int) throws -> Pixels {
        let file = root.appendingPathComponent("\(UUID().uuidString).png")
        let cap = Process(); cap.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        cap.arguments = ["-x", "-o", "-l", "\(number)", file.path]
        try cap.run(); cap.waitUntilExit()
        guard let src = CGImageSourceCreateWithURL(file as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil)
        else { throw Failure(description: "screen capture is not allowed for this terminal") }
        return Pixels(img, width: width, corners: corners)
    }

    /// Glide to a button, press it, and show what it did once `settled` is on screen.
    func press(_ label: String, settled: String, hold: Double = 1.3) throws {
        try move(to: label)
        gif.add(screen.pointer(at.0, at.1, pressed: true), seconds: 0.18, fresh: false)
        try walk.press(label)
        try walk.expect(settled)
        Thread.sleep(forTimeInterval: 0.9)  // let animations finish
        screen = try Film.still(number, width)
        gif.add(screen.pointer(at.0, at.1, pressed: false), seconds: hold, fresh: true)
    }

    func move(to label: String, hold: Double = 0.25) throws {
        let e = try walk.element(label)
        var pos = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(attr(e, kAXPositionAttribute) as! AXValue, .cgPoint, &pos)
        AXValueGetValue(attr(e, kAXSizeAttribute) as! AXValue, .cgSize, &size)
        let k = Double(width) / window.width
        let to = ((pos.x + size.width * 0.55 - window.minX) * k, (pos.y + size.height * 0.55 - window.minY) * k)
        let from = at, steps = 12
        for i in 1...steps {
            let t = Double(i) / Double(steps), e = t * t * (3 - 2 * t)
            at = (from.0 + (to.0 - from.0) * e, from.1 + (to.1 - from.1) * e)
            gif.add(screen.pointer(at.0, at.1, pressed: false), seconds: i == steps ? hold : 0.05, fresh: false)
        }
    }
}

/// docs/demo/<film>-<look>.gif.
func record(to dir: URL, looks: [String]) throws {
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let films: [(String, String, (Film) throws -> Void)] = [
        ("retakes", "retakes", { f in
            try f.press("Look closer at photo 2", settled: "2 of 5", hold: 1.6)
            try f.press("Done", settled: "4 groups left", hold: 0.8)
            try f.press("All look right", settled: "11 photos from 4 groups", hold: 1.5)
            try f.press("See the 11 ready to delete", settled: "Delete 11 from Photos…", hold: 1.2)
            try f.move(to: "Delete 11 from Photos…", hold: 2)
        }),
        ("best-of", "bestOf", { f in
            try f.press("Photo 4, not picked", settled: "Export 4 to best-of", hold: 1)
            try f.press("Export 4 to best-of", settled: "Exported 4 photos", hold: 1.6)
            try f.press("Exported", settled: "Show in Finder", hold: 0.8)
            try f.move(to: "Show in Finder", hold: 2)
        }),
    ]
    for (name, section, play) in films {
        for look in looks {
            let w = try Walk(script: "\(look),size:1280x800,section:\(section)")
            defer { w.close() }
            Thread.sleep(forTimeInterval: 2.6)  // the scripted look and size
            Film.corners = look == "dark" ? CGColor(red: 13 / 255, green: 17 / 255, blue: 23 / 255, alpha: 1) : CGColor(gray: 1, alpha: 1)
            let f = try Film(w, width: 1000)
            try play(f)
            let data = f.gif.finish()
            let file = dir.appendingPathComponent("\(name)-\(look).gif")
            try data.write(to: file)
            print("gif: \(file.lastPathComponent) \(data.count / 1024) KB")
        }
    }
}

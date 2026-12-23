import Cocoa
import QuartzCore

typealias R = NSRect
typealias P = NSPoint
typealias C = NSColor
func color(_ hex: Int, _ alpha: CGFloat = 1) -> C {
    C(
        srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func pill(_ rect: R, _ radius: CGFloat, _ c: C, _ line: C? = nil, _ w: CGFloat = 1) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    c.setFill()
    path.fill()
    if let line {
        line.setStroke()
        path.lineWidth = w
        path.stroke()
    }
}

func bitmap(_ size: NSSize, _ draw: () -> Void) -> CGImage {
    let scale: CGFloat = 3
    let ctx = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()!
}

func face(_ value: String, top: Bool) -> CGImage {
    bitmap(NSSize(width: 200, height: 108)) {
        let ctx = NSGraphicsContext.current!.cgContext
        if !top { ctx.translateBy(x: 0, y: 108) }
        let rect = R(x: 0, y: -108, width: 200, height: 216)
        let path = NSBezierPath(roundedRect: rect, xRadius: 25, yRadius: 25)
        NSGradient(starting: color(0xffffff, 0.115), ending: color(0x16182a, 0.085))!.draw(
            in: path, angle: 270)
        let base =
            NSFont(name: "DINCondensed-Bold", size: 160) ?? NSFont.systemFont(ofSize: 160, weight: .bold)
        let font = CTFontCreateWithName(base.fontName as CFString, 160, nil)
        for (i, rune) in value.utf16.enumerated() {
            var ch = rune
            var glyph = CGGlyph()
            guard CTFontGetGlyphsForCharacters(font, &ch, &glyph, 1),
                let shape = CTFontCreatePathForGlyph(font, glyph, nil)
            else { continue }
            let box = shape.boundingBoxOfPath
            let height = 116.0
            let width = ch == 49 ? 29.5 : 48.0
            ctx.saveGState()
            ctx.translateBy(x: i == 0 ? 59 : 141, y: 0)
            ctx.scaleBy(x: width / box.width, y: height / box.height)
            ctx.translateBy(x: -box.midX, y: -box.midY)
            ctx.addPath(shape)
            ctx.setFillColor(color(0xfffcff, 0.91).cgColor)
            ctx.setStrokeColor(color(0xfffcff, 0.91).cgColor)
            ctx.setLineWidth(1.15)
            ctx.drawPath(using: .fillStroke)
            ctx.restoreGState()
        }
        ctx.clear(R(x: 0, y: -1, width: 200, height: 2))
        pill(R(x: 0, y: -1, width: 200, height: 2), 0, color(0x101121, 0.24))
        for x in [0.0, 195.0] { pill(R(x: x, y: -3, width: 5, height: 6), 1.3, color(0x151321, 0.25)) }
    }
}

/// Render both halves at the same scale to keep the split aligned as the card resizes.
final class FlipPair {
    let root = CALayer(), upper = CALayer(), lower = CALayer(), flap = CALayer(), back = CALayer()
    var value = ""
    init(_ parent: CALayer, _ x: CGFloat) {
        root.frame = R(x: x, y: 0, width: 200, height: 216)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 770
        root.sublayerTransform = perspective
        parent.addSublayer(root)
        for (l, up) in [(upper, true), (lower, false), (flap, true), (back, false)] {
            l.bounds = R(x: 0, y: 0, width: 200, height: 108)
            l.anchorPoint = P(x: 0.5, y: up ? 0 : 1)
            l.position = P(x: 100, y: 108)
            l.contentsScale = 3
            root.addSublayer(l)
        }
    }

    func show(_ next: String, animate: Bool) {
        guard next != value else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [flap, back, lower] { l.removeAllAnimations() }
        let old = upper.contents
        upper.contents = face(next, top: true)
        lower.contents = face(next, top: false)
        flap.opacity = 0
        back.opacity = 0
        if animate && !value.isEmpty && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            flap.contents = old
            back.contents = lower.contents
            let start = CACurrentMediaTime()
            let half = 0.22
            func transition(
                _ l: CALayer, _ key: String, _ a: Double, _ b: Double, _ offset: Double,
                _ timing: CAMediaTimingFunctionName
            ) {
                let anim = CABasicAnimation(keyPath: key)
                anim.fromValue = a
                anim.toValue = b
                anim.duration = half
                anim.beginTime = start + offset
                anim.timingFunction = CAMediaTimingFunction(name: timing)
                l.add(anim, forKey: key)
            }
            let prior = CABasicAnimation(keyPath: "contents")
            prior.fromValue = face(value, top: false)
            prior.toValue = prior.fromValue
            prior.duration = half
            lower.add(prior, forKey: "contents")
            transition(flap, "opacity", 1, 1, 0, .linear)
            transition(flap, "transform.rotation.x", 0, .pi / 2, 0, .easeIn)
            transition(back, "opacity", 1, 1, half, .linear)
            transition(back, "transform.rotation.x", -.pi / 2, 0, half, .easeOut)
        }
        value = next
        CATransaction.commit()
    }
}

final class ClockView: NSView {
    var hour: FlipPair!, minute: FlipPair!
    let stage = CALayer()
    var glass = [NSVisualEffectView]()
    init() {
        super.init(frame: R(x: 0, y: 0, width: 418, height: 216))
        wantsLayer = true
        for _ in 0..<2 {
            let v = NSVisualEffectView(frame: .zero)
            v.material = .hudWindow
            v.appearance = NSAppearance(named: .darkAqua)
            v.state = .active
            v.blendingMode = .behindWindow
            v.wantsLayer = true
            v.layer!.masksToBounds = true
            addSubview(v)
            glass.append(v)
        }
        let front = NSView(frame: bounds)
        front.wantsLayer = true
        front.autoresizingMask = [.width, .height]
        stage.anchorPoint = .zero
        stage.position = .zero
        stage.bounds = R(x: 0, y: 0, width: 418, height: 216)
        front.layer!.addSublayer(stage)
        addSubview(front)
        hour = FlipPair(stage, 0)
        minute = FlipPair(stage, 218)
    }
    required init?(coder: NSCoder) { fatalError() }
    func style(_ scale: Double, _ opacity: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        for (i, v) in glass.enumerated() {
            v.frame = R(x: Double(i) * 218 * scale, y: 0, width: 200 * scale, height: 216 * scale)
            v.layer!.cornerRadius = 25 * scale
            v.alphaValue = opacity
            v.maskImage = NSImage(size: v.bounds.size, flipped: false) { r in
                pill(r, 25 * scale, .black)
                return true
            }
        }
        CATransaction.commit()
    }

    func update(_ animate: Bool = true) {
        let parts = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: Date())
        hour.show(String(format: "%02d", parts.hour ?? 0), animate: animate)
        minute.show(String(format: "%02d", parts.minute ?? 0), animate: animate)
    }
}

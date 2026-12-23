import Cocoa

enum DeskMark {
    // The same ear and cheek silhouette at menu and application sizes.
    private static func head() -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: P(x: 4, y: 52))
        p.curve(to: P(x: 5, y: 92), controlPoint1: P(x: 2, y: 70), controlPoint2: P(x: 1, y: 90))
        p.curve(to: P(x: 33, y: 77), controlPoint1: P(x: 10, y: 95), controlPoint2: P(x: 26, y: 83))
        p.curve(to: P(x: 67, y: 77), controlPoint1: P(x: 44, y: 80), controlPoint2: P(x: 56, y: 80))
        p.curve(to: P(x: 95, y: 92), controlPoint1: P(x: 74, y: 83), controlPoint2: P(x: 90, y: 95))
        p.curve(to: P(x: 96, y: 52), controlPoint1: P(x: 99, y: 90), controlPoint2: P(x: 98, y: 70))
        p.curve(to: P(x: 50, y: 9), controlPoint1: P(x: 109, y: 16), controlPoint2: P(x: 75, y: 9))
        p.curve(to: P(x: 4, y: 52), controlPoint1: P(x: 25, y: 9), controlPoint2: P(x: -9, y: 16))
        p.close()
        return p
    }

    private static func patch(_ start: P, _ segments: [(P, P, P)], _ tint: C) {
        let path = NSBezierPath()
        path.move(to: start)
        for (a, b, end) in segments { path.curve(to: end, controlPoint1: a, controlPoint2: b) }
        path.close()
        tint.setFill()
        path.fill()
    }

    private static func chin(_ tint: C) {
        patch(
            P(x: 50, y: 58),
            [
                (P(x: 45, y: 50), P(x: 49, y: 36), P(x: 29, y: 30)),
                (P(x: 11, y: 24), P(x: 14, y: 13), P(x: 5, y: 7)),
                (P(x: 28, y: 1), P(x: 70, y: 1), P(x: 90, y: 6)),
                (P(x: 87, y: 21), P(x: 83, y: 24), P(x: 67, y: 29)),
                (P(x: 52, y: 34), P(x: 56, y: 48), P(x: 50, y: 58)),
            ], tint)
    }

    static func menuIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            g.saveGState()
            defer { g.restoreGState() }
            g.translateBy(x: 0.5, y: 0.25)
            g.scaleBy(x: 0.17, y: 0.17)
            C.black.setFill()
            head().fill()
            g.setBlendMode(.clear)
            for x in [26.0, 62.0] { g.fillEllipse(in: R(x: x, y: 35, width: 12, height: 20)) }
            g.saveGState()
            g.translateBy(x: 0, y: -10)
            chin(.black)
            g.restoreGState()
            g.setBlendMode(.normal)
            g.fillEllipse(in: R(x: 45, y: 21, width: 10, height: 8))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "DeskKitty"
        return image
    }
}

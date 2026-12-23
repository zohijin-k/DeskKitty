import Foundation

typealias Geometry = [Piece: CGRect]

/// Deltas survive display-origin changes. A manual edit of a displaced card
/// supersedes its automatic return location.
struct PushHistory: Codable {
    private var offsets: [Piece: [Piece: CGRect]] = [:]

    func resting(_ root: Piece, in frames: Geometry) -> Geometry {
        var base = frames
        for (key, d) in offsets[root] ?? [:] {
            guard let r = frames[key] else { continue }
            base[key] = CGRect(
                x: r.minX + d.origin.x, y: r.minY + d.origin.y,
                width: r.width + d.size.width, height: r.height + d.size.height)
        }
        return base
    }

    mutating func forget(_ key: Piece) {
        offsets[key] = nil
        for driver in Array(offsets.keys) where offsets[driver]?[key] != nil {
            offsets[driver] = nil
        }
    }

    mutating func record(_ root: Piece, base: Geometry, result: Geometry) {
        forget(root)
        var changes = Geometry()
        for (key, r) in result {
            guard let old = base[key], old != r else { continue }
            forget(key)
            changes[key] = CGRect(
                x: old.minX - r.minX, y: old.minY - r.minY,
                width: old.width - r.width, height: old.height - r.height)
        }
        if changes.keys.contains(where: { $0 != root }) { offsets[root] = changes }
    }
}

enum SmartLayout {
    static let gap: CGFloat = 16
    static let magnet: CGFloat = 6

    static func snap(_ proposed: CGRect, against others: [CGRect], corner: Int?, proportional: Bool)
        -> CGRect
    {
        var xs: [CGFloat] = []
        var ys: [CGFloat] = []
        let left = (corner ?? 1) % 2 == 0
        let lower = (corner ?? 0) < 2
        let r = proposed
        for n in others {
            if n.maxY >= r.minY - 48 && n.minY <= r.maxY + 48 {
                if corner == nil || left { xs += [n.minX - r.minX, n.maxX + gap - r.minX] }
                if corner == nil || !left { xs += [n.maxX - r.maxX, n.minX - gap - r.maxX] }
            }
            if n.maxX >= r.minX - 48 && n.minX <= r.maxX + 48 {
                if corner == nil || lower { ys += [n.minY - r.minY, n.maxY + gap - r.minY] }
                if corner == nil || !lower { ys += [n.maxY - r.maxY, n.minY - gap - r.maxY] }
            }
        }
        func nearest(_ v: [CGFloat]) -> CGFloat {
            v.filter { abs($0) <= magnet }.min { abs($0) < abs($1) } ?? 0
        }
        let dx = nearest(xs)
        let dy = nearest(ys)
        guard corner != nil else { return r.offsetBy(dx: dx, dy: dy) }
        var w = r.width + (left ? -dx : dx)
        var h = r.height + (lower ? -dy : dy)
        if proportional {
            if dx != 0 && (dy == 0 || abs(dx) <= abs(dy)) {
                h = round(w * r.height / r.width)
            } else {
                w = round(h * r.width / r.height)
            }
        }
        return CGRect(
            x: left ? r.maxX - w : r.minX, y: lower ? r.maxY - h : r.minY, width: w, height: h)
    }

    // Evaluate every preview from the same resting positions. A reverse drag
    // therefore undoes the whole cascade without accumulating rounding errors.
    static func push(_ root: Piece, to target: CGRect, base: Geometry, area: CGRect) -> Geometry? {
        var result = base
        result[root] = target
        var queue = [root]
        var index = 0
        let keys = Piece.allCases.filter { $0 != root && base[$0] != nil }
        while index < queue.count {
            guard index <= base.count * base.count else { return nil }
            let key = queue[index]
            index += 1
            guard let r = result[key] else { return nil }
            let old = base[key] ?? target
            for other in keys where key != other {
                guard let b = result[other], let start = base[other] else { continue }
                let xGap = max(start.minX - old.maxX, old.minX - start.maxX)
                let yGap = max(start.minY - old.maxY, old.minY - start.maxY)
                let gx = xGap >= 0 ? min(gap, xGap) : gap
                let gy = yGap >= 0 ? min(gap, yGap) : gap
                let right = r.maxX + gx - b.minX
                let left = r.minX - gx - b.maxX
                let down = r.minY - gy - b.maxY
                let up = r.maxY + gy - b.minY
                guard right > 0, left < 0, down < 0, up > 0 else { continue }
                // Do not disturb unrelated overlaps left by explicit free placement.
                if key != root && old.intersects(start) && !r.intersects(b) { continue }
                let dx = start.midX >= old.midX ? right : left
                let dy = start.midY >= old.midY ? up : down
                let vertical: Bool
                if (yGap >= 0) != (xGap >= 0) {
                    vertical = yGap >= 0
                } else {
                    vertical = abs(dy) <= abs(dx)
                }
                let moved = b.offsetBy(dx: vertical ? 0 : dx, dy: vertical ? dy : 0)
                let margin: CGFloat = other.isCard ? 8 : 1
                guard area.insetBy(dx: margin, dy: margin).contains(moved) else { return nil }
                result[other] = moved
                queue.append(other)
            }
        }
        guard !keys.contains(where: { target.intersects(result[$0]!) }) else { return nil }
        return result
    }

    /// Cap only the active gesture at the last fitting point before an edge.
    static func fit(
        _ root: Piece, from start: CGRect, to target: CGRect, base: Geometry,
        area: CGRect, bound: (CGRect) -> CGRect
    ) -> Geometry? {
        if let full = push(root, to: target, base: base, area: area) { return full }
        guard area.contains(start) else { return nil }
        var best = push(root, to: start, base: base, area: area)
        var low: CGFloat = 0
        var high: CGFloat = 1
        for _ in 0..<13 {
            let t = (low + high) / 2
            func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
            let trial = bound(
                CGRect(
                    x: mix(start.minX, target.minX), y: mix(start.minY, target.minY),
                    width: mix(start.width, target.width), height: mix(start.height, target.height)))
            if let next = push(root, to: trial, base: base, area: area) {
                low = t
                best = next
            } else {
                high = t
            }
        }
        return best
    }
}

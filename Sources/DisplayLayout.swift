import CoreGraphics
import Foundation

/// Raw values are persisted. Append widgets without renumbering existing cases.
enum Piece: Int, CaseIterable, Codable {
    case clock, weather, calendar, reminders, shelf, garden, monitor, terminal, focus, today, terminal2,
        terminal3, terminal4
    static let terminals: [Piece] = [.terminal, .terminal2, .terminal3, .terminal4]
    var isTerminal: Bool { Self.terminals.contains(self) }
    var label: String {
        [
            "시계", "날씨", "달력", "미리 알림", "폴더", "GitHub 잔디", "시스템 모니터", "터미널", "포모도로", "To do list", "터미널 2",
            "터미널 3",
            "터미널 4",
        ][rawValue]
    }
    var isCard: Bool { self != .clock && self != .shelf && !isTerminal }
    var minimum: CGSize {
        switch self {
        case .focus: return CGSize(width: 200, height: 64)
        case .today: return CGSize(width: 160, height: 121)
        case .terminal, .terminal2, .terminal3, .terminal4: return CGSize(width: 285, height: 148)
        case .clock: return CGSize(width: 154, height: 80)
        case .weather: return CGSize(width: 122, height: 62)
        case .calendar: return CGSize(width: 146, height: 60)
        case .reminders: return CGSize(width: 146, height: 121)
        case .garden: return CGSize(width: 218, height: 98)
        case .monitor: return CGSize(width: 146, height: 98)
        case .shelf: return CGSize(width: 155, height: 66)
        }
    }
}

enum DisplayLayout {
    /// Keep the screen with the largest visible portion. When a monitor is
    /// disconnected return to the primary screen without replacing saved frames.
    static func region(for frame: CGRect, screens: [CGRect]) -> CGRect? {
        var best = screens.first
        var score: CGFloat = 0
        for screen in screens {
            let overlap = frame.intersection(screen)
            guard !overlap.isNull else { continue }
            let size = overlap.width * overlap.height
            if size > score {
                best = screen
                score = size
            }
        }
        return best
    }

    static func bounded(
        _ key: Piece, _ proposed: CGRect, within area: CGRect, shelf: CGSize, horizontal: Bool
    ) -> CGRect {
        let border: CGFloat = key.isCard ? 8 : 1
        let f = area.insetBy(dx: border, dy: border)
        guard f.width >= 1, f.height >= 1 else { return area }
        var w = min(f.width, max(key.minimum.width, proposed.width))
        var h = min(f.height, max(key.minimum.height, proposed.height))
        if key == .clock {
            h = round(w * 216 / 418)
            if h > f.height {
                h = f.height
                w = floor(h * 418 / 216)
            }
        }
        if key == .shelf {
            let requested = horizontal ? proposed.height / shelf.height : proposed.width / shelf.width
            let k = min(max(0.7, requested), f.width / shelf.width, f.height / shelf.height)
            w = round(shelf.width * k)
            h = round(shelf.height * k)
        }
        w = min(f.width, max(1, round(w)))
        h = min(f.height, max(1, round(h)))
        let x = max(f.minX, min(round(proposed.minX), f.maxX - w))
        let y = max(f.minY, min(round(proposed.maxY - h), f.maxY - h))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Try free edges before accepting an overlap on a smaller screen.
    static func vacant(_ frame: CGRect, within area: CGRect, occupied: [CGRect]) -> CGRect? {
        let bounds = area.insetBy(dx: 8, dy: 8)
        let xs = [frame.minX, bounds.minX, bounds.maxX - frame.width] + occupied.map { $0.maxX + 16 }
        let ys =
            [frame.minY, bounds.minY, bounds.maxY - frame.height]
            + occupied.map { $0.minY - 16 - frame.height }
        var result: CGRect?
        var best = CGFloat.infinity
        for x in xs {
            for y in ys {
                let r = CGRect(origin: CGPoint(x: x, y: y), size: frame.size)
                guard bounds.contains(r),
                    !occupied.contains(where: { $0.insetBy(dx: -8, dy: -8).intersects(r) })
                else { continue }
                let distance = abs(x - frame.minX) + abs(y - frame.minY)
                if distance < best {
                    result = r
                    best = distance
                }
            }
        }
        return result
    }
}

import Cocoa

/// The original values 0...5 still mean shortcut, count, or a fixed preview.
enum ReminderList {
    static let automatic = 6
    static let choices = [
        "바로가기만", "남은 개수만", "개수와 제목 2개", "개수와 제목 3개", "개수와 제목 4개", "개수와 제목 5개",
        "위젯 높이에 맞춤",
    ]
    static let font = NSFont.systemFont(ofSize: 11.8, weight: .medium)
    static let colors = [0xffbfab, 0x9be1ff, 0xb3edd6, 0xffdf92, 0xd9c2ff]
    static let step: CGFloat = 18

    static func capacity(_ height: CGFloat) -> Int {
        max(0, Int((height - 40) / step))
    }

    /// Fetch once for the tallest connected screen. Live resizing only redraws.
    static func titleLimit(mode: Int, screenHeight: CGFloat) -> Int {
        switch mode {
        case automatic: return capacity(screenHeight)
        case 2...5: return mode
        default: return 0
        }
    }

    struct Row {
        let title: String
        let rect: CGRect
        let marker: CGPoint
        let wraps: Bool
    }

    static func rows(_ titles: [String], in tile: CGRect) -> [Row] {
        let slots = capacity(tile.height)
        let count = min(titles.count, slots)
        guard count > 0 else { return [] }
        // Show as many different items as possible before wrapping longer titles.
        var spare = slots - count
        let width = max(1, tile.width - 49)
        var y = tile.maxY - 36
        var result: [Row] = []
        for title in titles.prefix(count) {
            let wraps = spare > 0 && (title as NSString).size(withAttributes: [.font: font]).width > width
            if wraps { spare -= 1 }
            let height = wraps ? 2 * step : step
            let rect = CGRect(x: tile.minX + 34, y: y - height, width: width, height: height)
            result.append(
                Row(
                    title: title, rect: rect, marker: CGPoint(x: tile.minX + 21, y: y - step / 2),
                    wraps: wraps))
            y -= height
        }
        return result
    }

    static func draw(_ titles: [String], in tile: CGRect) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let single = NSMutableParagraphStyle()
        single.lineBreakMode = .byTruncatingTail
        for (index, row) in rows(titles, in: tile).enumerated() {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: NSColor.white,
                .paragraphStyle: row.wraps ? paragraph : single,
            ]
            let p = row.marker
            pill(
                CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8), 4, .clear,
                color(colors[index % colors.count]), 1.45)
            let title = row.title as NSString
            if row.wraps {
                title.draw(
                    with: row.rect,
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine, .usesFontLeading],
                    attributes: attributes)
            } else {
                let h = min(step, ceil(title.size(withAttributes: attributes).height) + 1)
                title.draw(
                    in: CGRect(x: row.rect.minX, y: row.rect.midY - h / 2, width: row.rect.width, height: h),
                    withAttributes: attributes)
            }
        }
    }
}

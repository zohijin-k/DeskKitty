import Cocoa
import UniformTypeIdentifiers

struct ShelfEntry {
    let url: URL
    var pin: UUID? = nil
    var name: String { url.lastPathComponent }
}
let desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
func directory(_ url: URL) -> Bool {
    var dir: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &dir) && dir.boolValue
}

func currentFolders() -> [ShelfEntry] {
    let added = shortcutsList.resolved
    let area = NSScreen.screens.first?.visibleFrame ?? R(x: 0, y: 0, width: 1280, height: 720)
    let capacity = max(2, Int(min((area.width - 284) / 118, (area.height - 86) / 53)))
    return Array(added.suffix(capacity))
}
var entries = currentFolders()
private let folderIcon = NSWorkspace.shared.icon(for: UTType.folder)
func folderMark(_ rect: R) {
    folderIcon.draw(
        in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
        hints: [.interpolation: NSImageInterpolation.high.rawValue])
}

func caption(
    _ s: String, x: Double, y: Double, size: Double, weight: NSFont.Weight = .semibold, center: Bool = false,
    alpha: Double = 1
) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let attr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color(0xffffff, alpha)]
    let extent = (s as NSString).size(withAttributes: attr)
    (s as NSString).draw(
        at: P(x: x - (center ? extent.width / 2 : 0), y: y - extent.height / 2), withAttributes: attr)
}

func shelfRow(_ item: ShelfEntry, _ y: CGFloat, _ active: Bool = false) {
    if active { pill(R(x: 10, y: y + 1, width: 220, height: 51), 13, color(0xffffff, 0.12)) }
    folderMark(R(x: 18, y: y + 6, width: 41, height: 41))
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingMiddle
    (item.name as NSString).draw(
        in: R(x: 69, y: y + 17, width: 133, height: 19),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .paragraphStyle: style,
            .foregroundColor: C.white,
        ])
    let arrow = NSBezierPath()
    arrow.move(to: P(x: 211, y: y + 30))
    arrow.line(to: P(x: 215, y: y + 26))
    arrow.line(to: P(x: 211, y: y + 22))
    color(0xffffff, 0.58).setStroke()
    arrow.lineWidth = 1.6
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.stroke()
}
var shelfHeight: CGFloat { CGFloat(57 + 53 * entries.count) }
func shelfPanel(_ hot: Int? = nil) {
    let rect = R(x: 0.5, y: 0.5, width: 239, height: shelfHeight - 1)
    let path = NSBezierPath(roundedRect: rect, xRadius: 23, yRadius: 23)
    NSGradient(starting: color(0xffffff, 0.125), ending: color(0xffffff, 0.015))!.draw(in: path, angle: 305)
    color(0xffffff, 0.32).setStroke()
    path.lineWidth = 0.8
    path.stroke()
    caption(entries.isEmpty ? "폴더 추가…" : "내 폴더", x: 22, y: shelfHeight - 27, size: 15, weight: .bold)
    for j in 0..<3 {
        pill(
            R(x: 204 + Double(j) * 5.3, y: shelfHeight - 28, width: 2.6, height: 2.6), 1.3,
            color(0xffffff, 0.8))
    }
    for i in entries.indices {
        let y = shelfHeight - 100 - Double(i * 53)
        shelfRow(entries[i], y, hot == i)
        if i < entries.count - 1 { pill(R(x: 69, y: y, width: 151, height: 0.6), 0.3, color(0xffffff, 0.2)) }
    }
}

let stripHeight: CGFloat = 96
func folderCell(_ index: Int, _ width: CGFloat) -> R {
    let step = (width - 16) / CGFloat(max(1, entries.count))
    return R(x: 8 + CGFloat(index) * step, y: 5, width: step, height: stripHeight - 10)
}

func stripPanel(_ width: CGFloat, _ hot: Int? = nil) {
    let outline = NSBezierPath(
        roundedRect: R(x: 0.5, y: 0.5, width: width - 1, height: stripHeight - 1), xRadius: 22, yRadius: 22)
    NSGradient(starting: color(0xffffff, 0.13), ending: color(0xffffff, 0.015))!.draw(in: outline, angle: 295)
    color(0xffffff, 0.30).setStroke()
    outline.lineWidth = 0.85
    outline.stroke()
    if entries.isEmpty {
        caption("＋  폴더 추가", x: width / 2, y: stripHeight / 2, size: 14, center: true)
    }
    for i in entries.indices {
        let entry = entries[i]
        let cell = folderCell(i, width)
        let x = cell.midX
        let active = hot == i
        if active { pill(cell.insetBy(dx: 1, dy: 1), 16, color(0xffffff, 0.14)) }
        let side = min(cell.width - 10, active ? 60.0 : 54.0)
        folderMark(R(x: x - side / 2, y: 58 - side / 2, width: side, height: side))
        let name = entry.name
        let size: CGFloat = 12.0
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        let a: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: C.white, .paragraphStyle: style,
        ]
        (name as NSString).draw(
            in: R(x: cell.minX + 1, y: 11, width: cell.width - 2, height: 17), withAttributes: a)
    }
}

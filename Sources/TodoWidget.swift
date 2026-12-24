import Cocoa

/// The cat-face check box. Its outline uses a 24-unit grid with y pointing down.
enum CatMark {
    private static let face: NSBezierPath = {
        func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
        let p = NSBezierPath()
        p.move(to: at(4.2, 3.4))
        p.curve(to: at(6.2, 2.4), controlPoint1: at(4.2, 2.3), controlPoint2: at(5.4, 1.8))
        p.line(to: at(9.3, 4.9))
        p.curve(to: at(14.7, 4.9), controlPoint1: at(11, 4.5), controlPoint2: at(13, 4.5))
        p.line(to: at(17.8, 2.4))
        p.curve(to: at(19.8, 3.4), controlPoint1: at(18.6, 1.8), controlPoint2: at(19.8, 2.3))
        p.line(to: at(19.8, 9))
        p.curve(to: at(21.5, 13.6), controlPoint1: at(21, 10.5), controlPoint2: at(21.5, 12))
        p.curve(to: at(12, 21.8), controlPoint1: at(21.5, 18.4), controlPoint2: at(17.3, 21.8))
        p.curve(to: at(2.5, 13.6), controlPoint1: at(6.7, 21.8), controlPoint2: at(2.5, 18.4))
        p.curve(to: at(4.2, 9), controlPoint1: at(2.5, 12), controlPoint2: at(3, 10.5))
        p.close()
        return p
    }()
    private static let tick: NSBezierPath = {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 7.6, y: 13.3))
        p.line(to: NSPoint(x: 10.8, y: 16.4))
        p.line(to: NSPoint(x: 16.6, y: 10))
        return p
    }()

    /// The middle of the face without the ears, and the full height with them.
    private static let middle: CGFloat = 13.4, bottom: CGFloat = 21.8, height: CGFloat = 20

    /// How far up the middle of the face is in a frame that just holds the head.
    static let faceLevel = (bottom - middle) / height

    /// A plain head in place of a circle, centered on the face and measured with the ears.
    static func head(at center: NSPoint, height full: CGFloat, _ tint: NSColor) {
        let k = full / height
        let shape = face.copy() as! NSBezierPath
        shape.transform(
            using: AffineTransform(
                m11: k, m12: 0, m21: 0, m22: -k, tX: center.x - 12 * k, tY: center.y + middle * k))
        tint.setFill()
        shape.fill()
    }

    static func draw(_ done: Bool, _ tint: Int, at center: NSPoint, size: CGFloat, check: Bool = true) {
        let k = size / 24
        let place = AffineTransform(
            m11: k, m12: 0, m21: 0, m22: -k, tX: center.x - size / 2, tY: center.y + size / 2)
        let shape = face.copy() as! NSBezierPath
        shape.transform(using: place)
        (done ? color(tint) : color(0x131424, 0.28)).setFill()
        shape.fill()
        guard done else {
            // An open box needs a clear outline to stand out on any wallpaper.
            shape.lineWidth = 2.2 * k
            shape.lineJoinStyle = .round
            color(0xffffff, 0.95).setStroke()
            shape.stroke()
            return
        }
        guard check else { return }
        let mark = tick.copy() as! NSBezierPath
        mark.transform(using: place)
        mark.lineWidth = 2.6 * k
        mark.lineCapStyle = .round
        mark.lineJoinStyle = .round
        color(0x1d2133).setStroke()
        mark.stroke()
    }
}

final class TodoCard: NSView {
    enum Target: Equatable {
        case item(UUID)
        case add(UUID)
        case open
    }
    /// Color for items without a category.
    static func tint(_ group: TodoGroup?, in list: TodoList) -> Int {
        group?.color ?? (list.groups.isEmpty ? TodoList.palette[0].1 : 0xd5d9e4)
    }
    static func dayText(_ day: Date, weekday: Bool) -> String {
        let c = Calendar.autoupdatingCurrent
        let date = "\(c.component(.month, from: day))월 \(c.component(.day, from: day))일"
        return weekday ? date + " " + dayNames[c.component(.weekday, from: day) - 1] : date
    }

    var list = TodoList() { didSet { update() } }
    var failed = false { didSet { update() } }
    var day = Date() { didSet { update() } }
    var clicked: (Target) -> Void = { _ in }
    var tile: NSRect { bounds.insetBy(dx: 8, dy: 4) }

    private let head: CGFloat = 27
    private let row: CGFloat = 21
    private let gap: CGFloat = 4
    private var viewport: NSRect {
        NSRect(x: tile.minX, y: tile.minY + 9, width: tile.width, height: max(0, tile.height - 45))
    }
    private(set) var offset: CGFloat = 0
    private var pressed: Target?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 256, height: 248))
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("To do list 열기")
        update()
    }
    required init?(coder: NSCoder) { nil }

    private var today: [TodoItem] { list.sections(day).flatMap(\.items) }

    private func update() {
        let items = today
        setAccessibilityValue("\(items.count)개 중 \(items.filter { $0.done != nil }.count)개 완료")
        needsDisplay = true
    }
    override func accessibilityPerformPress() -> Bool {
        clicked(.open)
        return true
    }

    private var overflow: CGFloat {
        let sections = list.sections(day)
        let heading = list.groups.isEmpty ? 0 : head
        let total =
            sections.reduce(0) { $0 + heading + CGFloat($1.items.count) * row }
            + gap * CGFloat(max(0, sections.count - 1))
        return max(0, total - viewport.height)
    }

    private struct Line {
        let rect: NSRect
        let group: TodoGroup?
        let item: TodoItem?
    }

    /// Rows from top to bottom, including the ones that are scrolled out of view.
    private func lines() -> [Line] {
        var y = viewport.maxY + min(offset, overflow)
        var result = [Line]()
        func append(_ height: CGFloat, _ group: TodoGroup?, _ item: TodoItem?) {
            y -= height
            result.append(
                Line(
                    rect: NSRect(x: tile.minX, y: y, width: tile.width, height: height), group: group,
                    item: item))
        }
        for section in list.sections(day) {
            if !list.groups.isEmpty { append(head, section.group, nil) }
            for item in section.items { append(row, section.group, item) }
            y -= gap
        }
        return result
    }

    private func heading(_ line: Line) -> (pill: NSRect, plus: NSRect, name: NSAttributedString) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let name = NSAttributedString(
            string: line.group?.name ?? "분류 없음",
            attributes: [
                .font: Self.rounded(11.5, .bold), .foregroundColor: color(Self.tint(line.group, in: list)),
                .paragraphStyle: style,
            ])
        let width = min(ceil(name.size().width) + 1, max(20, tile.width - 66))
        let pill = NSRect(
            x: tile.minX + 13, y: line.rect.midY - 10.5, width: width + (line.group == nil ? 20 : 37),
            height: 21)
        return (pill, NSRect(x: pill.maxX - 19.5, y: pill.midY - 8, width: 16, height: 16), name)
    }

    /// Where a check box or a plus button can be clicked now.
    func spots() -> [(target: Target, rect: NSRect)] {
        lines().compactMap { line in
            var spot: (Target, NSRect)?
            if let item = line.item {
                spot = (
                    .item(item.id), NSRect(x: tile.minX + 10, y: line.rect.minY, width: 27, height: row)
                )
            } else if let group = line.group {
                spot = (.add(group.id), heading(line).plus.insetBy(dx: -4.5, dy: -4))
            }
            guard let (target, rect) = spot else { return nil }
            let visible = rect.intersection(viewport)
            return visible.height > 4 ? (target, visible) : nil
        }
    }

    private func target(_ event: NSEvent) -> Target? {
        let p = convert(event.locationInWindow, from: nil)
        guard tile.contains(p) else { return nil }
        return spots().first { $0.rect.contains(p) }?.target ?? .open
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(tile, cursor: .pointingHand) }
    override func mouseDown(with event: NSEvent) { pressed = target(event) }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        if let pressed, target(event) == pressed { clicked(pressed) }
    }
    override func scrollWheel(with event: NSEvent) {
        scroll(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 2 * row)
    }
    func scroll(_ delta: CGFloat) {
        let next = min(max(0, offset - delta), overflow)
        guard next != offset else { return }
        offset = next
        needsDisplay = true
    }

    private static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    override func draw(_ rect: NSRect) {
        let shape = NSBezierPath(roundedRect: tile.insetBy(dx: 0.5, dy: 0.5), xRadius: 17, yRadius: 17)
        NSGradient(starting: color(0xffffff, 0.12), ending: color(0x131424, 0.12))!.draw(
            in: shape, angle: 290)
        color(0xffffff, 0.25).setStroke()
        shape.lineWidth = 0.7
        shape.stroke()

        func text(_ value: String, _ font: NSFont, _ alpha: CGFloat = 1) -> NSAttributedString {
            NSAttributedString(
                string: value, attributes: [.font: font, .foregroundColor: color(0xffffff, alpha)])
        }
        func put(_ value: NSAttributedString, _ x: CGFloat, _ y: CGFloat) {
            value.draw(at: NSPoint(x: x, y: y - value.size().height / 2))
        }
        let items = today
        let top = tile.maxY - 18
        let title = text("To do list", Self.rounded(14, .bold))
        put(title, tile.minX + 16, top)
        var right = tile.maxX - 17
        if !items.isEmpty {
            let done = items.filter { $0.done != nil }.count
            let count = text("\(done)/\(items.count)", Self.rounded(15, .bold))
            right -= count.size().width
            put(count, right, top)
        }
        // A narrow card keeps the count and drops the date.
        let left = tile.minX + 16 + title.size().width + 8
        let options = failed ? ["저장 안 됨"] : [true, false].map { Self.dayText(day, weekday: $0) }
        for value in options {
            let date = NSMutableAttributedString(
                attributedString: text(value, .systemFont(ofSize: 11, weight: .medium), 0.7))
            if failed {
                date.addAttribute(
                    .foregroundColor, value: color(0xffa7a0), range: NSRange(location: 0, length: date.length)
                )
            }
            guard left + date.size().width + 8 <= right else { continue }
            put(date, left, top - 0.5)
            break
        }
        pill(
            NSRect(x: tile.minX + 15, y: tile.maxY - 33.8, width: tile.width - 30, height: 0.8), 0.4,
            color(0xffffff, 0.25))

        guard !items.isEmpty || !list.groups.isEmpty else {
            let middle = tile.minY + (tile.height - 33) / 2
            CatMark.draw(
                true, TodoList.palette[0].1, at: NSPoint(x: tile.midX, y: middle + 12), size: 28)
            let hint = text("오늘 할 일 적기", .systemFont(ofSize: 13, weight: .medium))
            put(hint, tile.midX - hint.size().width / 2, middle - 17)
            return
        }
        drawLines()
    }

    private func drawLines() {
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        context.clip(to: viewport)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        for line in lines() where line.rect.intersects(viewport) {
            let y = line.rect.midY
            if let item = line.item {
                let done = item.done != nil
                CatMark.draw(
                    done, Self.tint(line.group, in: list), at: NSPoint(x: tile.minX + 23, y: y), size: 17)
                let title = NSAttributedString(
                    string: item.title,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 12, weight: .medium), .paragraphStyle: style,
                        .foregroundColor: color(0xffffff, done ? 0.55 : 1),
                    ])
                let height = ceil(title.size().height)
                title.draw(
                    in: NSRect(
                        x: tile.minX + 37, y: y - height / 2, width: max(20, tile.width - 52), height: height)
                )
            } else {
                let (box, plus, name) = heading(line)
                pill(box, 10.5, color(0xffffff, 0.13))
                let height = ceil(name.size().height)
                name.draw(
                    in: NSRect(
                        x: box.minX + 10, y: y - height / 2, width: box.width - (line.group == nil ? 19 : 36),
                        height: height))
                guard line.group != nil else { continue }
                pill(plus, 8, color(0xffffff, 0.2))
                pill(NSRect(x: plus.midX - 3.6, y: y - 0.7, width: 7.2, height: 1.4), 0.7, .white)
                pill(NSRect(x: plus.midX - 0.7, y: y - 3.6, width: 1.4, height: 7.2), 0.7, .white)
            }
        }
        context.restoreGState()
        let hidden = overflow
        guard hidden > 0 else { return }
        let view = viewport
        let thumb = max(16, view.height * view.height / (view.height + hidden))
        let y = view.maxY - thumb - (view.height - thumb) * min(offset, hidden) / hidden
        pill(NSRect(x: tile.maxX - 7, y: y, width: 3, height: thumb), 1.5, color(0xffffff, 0.35))
    }
}

/// Today's to-do list. It is separate from Reminders and stays on this Mac.
final class TodoWidget: GlassWidget<TodoCard> {
    let store: TodoStore
    private(set) lazy var window = TodoWindow(store) { [unowned self] in
        panel.frame.insetBy(dx: 8, dy: 4)
    }
    private var opened = false

    init() {
        var file: URL?
        if !testing {
            file = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support")
                .appendingPathComponent(Bundle.main.bundleIdentifier! + "/today.json")
        }
        store = TodoStore(file: file)
        super.init(TodoCard(), title: "To do list")
        store.changed = { [weak self] in self?.reload() }
        view.clicked = { [weak self] target in
            switch target {
            case .item(let id): self?.store.change { $0.toggle(id) }
            case .add(let id): self?.open(id)
            case .open: self?.open()
            }
        }
        reload()
    }

    private func reload() {
        view.list = store.list
        view.failed = store.failed
        if opened { window.fill() }
    }

    func open(_ group: UUID? = nil) {
        opened = true
        window.open(group)
    }

    func addGroup() {
        open()
        window.newGroup()
    }

    /// Finished items leave the list when the date changes.
    func refreshDay(_ now: Date = Date()) {
        guard !Calendar.autoupdatingCurrent.isDate(now, inSameDayAs: view.day) else { return }
        view.day = now
        if opened { window.fill() }
    }

    /// Save a title that is still being edited.
    func finish() { if opened { window.commit() } }
}

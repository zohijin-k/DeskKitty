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
        case open
        case previous
        case next
        case pick
        case write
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

    var list = TodoList() {
        didSet {
            composer.update(list)
            place()
            update()
        }
    }
    var failed = false { didSet { update() } }
    /// The current day.
    var day = Date() { didSet { update() } }
    /// An earlier day that is shown in place of today.
    var shown: Date? {
        didSet {
            offset = 0
            update()
        }
    }
    var clicked: (Target) -> Void = { _ in }
    var tile: NSRect { bounds.insetBy(dx: 8, dy: 4) }

    private let head: CGFloat = 27
    private let row: CGFloat = 21
    private let gap: CGFloat = 4
    private var viewport: NSRect {
        let bottom = tile.minY + (composing ? composer.height : 9)
        return NSRect(x: tile.minX, y: bottom, width: tile.width, height: max(0, tile.maxY - 36 - bottom))
    }
    /// The only button that adds. It stays in its corner and also enters what is written.
    private var plus: NSRect { NSRect(x: tile.maxX - 40, y: tile.minY + 10, width: 28, height: 28) }

    let composer = TodoComposer()
    var composing = false {
        didSet {
            composer.isHidden = !composing
            place()
            offset = min(offset, overflow)
            update()
        }
    }
    private func place() {
        composer.frame = NSRect(x: tile.minX, y: tile.minY, width: tile.width, height: composer.height)
    }
    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        place()
    }
    private(set) var offset: CGFloat = 0
    private var pressed: Target?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 256, height: 248))
        wantsLayer = true
        composer.isHidden = true
        addSubview(composer)
        place()
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("To do list 열기")
        let actions: [(String, Target)] = [
            ("이전 날", .previous), ("다음 날", .next), ("달력에서 날짜 고르기", .pick),
            ("할 일 적기", .write),
        ]
        setAccessibilityCustomActions(
            actions.map { name, target in
                NSAccessibilityCustomAction(name: name) { [weak self] in
                    self?.clicked(target)
                    return true
                }
            })
        update()
    }
    required init?(coder: NSCoder) { nil }

    /// Only the categories with something to show.
    private var sections: [TodoList.Section] {
        list.sections(on: shown ?? day, now: day).filter { !$0.items.isEmpty }
    }

    private func update() {
        let items = sections.flatMap(\.items)
        setAccessibilityValue(
            Self.dayText(shown ?? day, weekday: false)
                + ", \(items.count)개 중 \(items.filter { $0.done != nil }.count)개 완료")
        needsDisplay = true
    }
    override func accessibilityPerformPress() -> Bool {
        clicked(.open)
        return true
    }

    private enum Kind {
        case heading(TodoGroup?)
        case item(TodoItem, TodoGroup?)
    }
    private struct Line {
        let rect: NSRect
        let kind: Kind
    }

    /// Every row and the space above it.
    private func content() -> [(space: CGFloat, height: CGFloat, kind: Kind)] {
        var result = [(space: CGFloat, height: CGFloat, kind: Kind)]()
        for section in sections {
            var space = result.isEmpty ? 0 : gap
            if !list.groups.isEmpty {
                result.append((space, head, .heading(section.group)))
                space = 0
            }
            for item in section.items {
                result.append((space, row, .item(item, section.group)))
                space = 0
            }
        }
        return result
    }

    private var overflow: CGFloat {
        max(0, content().reduce(0) { $0 + $1.space + $1.height } - viewport.height)
    }

    /// Rows from top to bottom, including the ones that are scrolled out of view.
    private func lines() -> [Line] {
        var y = viewport.maxY + min(offset, overflow)
        return content().map { entry in
            y -= entry.space + entry.height
            return Line(
                rect: NSRect(x: tile.minX, y: y, width: tile.width, height: entry.height), kind: entry.kind)
        }
    }

    private func heading(_ group: TodoGroup?, _ line: Line) -> (pill: NSRect, name: NSAttributedString) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let name = NSAttributedString(
            string: group?.name ?? "분류 없음",
            attributes: [
                .font: Self.rounded(11.5, .bold), .foregroundColor: color(Self.tint(group, in: list)),
                .paragraphStyle: style,
            ])
        let width = min(ceil(name.size().width) + 1, max(20, tile.width - 66))
        return (NSRect(x: tile.minX + 13, y: line.rect.midY - 10.5, width: width + 20, height: 21), name)
    }

    /// Where a check box or the plus button can be clicked now.
    func spots() -> [(target: Target, rect: NSRect)] {
        let boxes: [(target: Target, rect: NSRect)] = lines().compactMap { line in
            guard case .item(let item, _) = line.kind else { return nil }
            let rect = NSRect(x: tile.minX + 10, y: line.rect.minY, width: 27, height: row)
                .intersection(viewport)
            return rect.height > 4 ? (.item(item.id), rect) : nil
        }
        // Items are only added to today.
        return boxes + (shown == nil ? [(.write, plus.insetBy(dx: -4, dy: -4))] : [])
    }

    /// Scrolls just enough to show an item.
    func reveal(_ id: UUID) {
        let line = lines().first {
            if case .item(let item, _) = $0.kind { return item.id == id } else { return false }
        }
        guard let rect = line?.rect else { return }
        if rect.minY < viewport.minY { scroll(rect.minY - viewport.minY) }
        if rect.maxY > viewport.maxY { scroll(rect.maxY - viewport.maxY) }
    }

    private func target(_ event: NSEvent) -> Target? {
        let p = convert(event.locationInWindow, from: nil)
        guard tile.contains(p) else { return nil }
        let nav = navigation()
        for (rect, target) in [
            (nav.previous, Target.previous), (nav.next, .next), (nav.date, .pick),
        ] where rect.contains(p) { return target }
        if let spot = spots().first(where: { $0.rect.contains(p) }) { return spot.target }
        return composing && composer.frame.contains(p) ? nil : .open
    }

    private static let dateFont = rounded(12.5, .semibold)
    private static func width(_ text: String, _ font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
    private static let titleFont = rounded(14, .bold)
    private var title: String { failed ? "저장 안 됨" : "To do list" }

    /// The arrows and the date. The date has a fixed width, so the arrows stay under the pointer.
    /// A narrow card drops the weekday first and then the title.
    func navigation() -> (previous: NSRect, date: NSRect, next: NSRect, text: String, titled: Bool) {
        let arrow: CGFloat = 24
        let left = tile.minX + 16 + Self.width(title, Self.titleFont) + 4
        let end = tile.maxX - 8
        func fits(_ weekday: Bool) -> CGFloat? {
            let slot = Self.width("12월 30일" + (weekday ? " 수" : ""), Self.dateFont) + 2
            return end - slot - 2 * arrow >= left ? slot : nil
        }
        let long = fits(true)
        let short = long == nil ? fits(false) : nil
        let titled = long != nil || short != nil
        let slot =
            long ?? short ?? min(Self.width("12월 30일 수", Self.dateFont) + 2, tile.width - 2 * arrow - 8)
        let x = titled ? end - slot - 2 * arrow : tile.midX - slot / 2 - arrow
        let y = tile.maxY - 32
        return (
            NSRect(x: x, y: y, width: arrow, height: 28),
            NSRect(x: x + arrow, y: y, width: slot, height: 28),
            NSRect(x: x + arrow + slot, y: y, width: arrow, height: 28),
            Self.dayText(shown ?? day, weekday: short == nil), titled
        )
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
        let top = tile.maxY - 18
        let nav = navigation()
        if nav.titled {
            let ink = failed ? color(0xffa7a0) : .white
            put(
                NSAttributedString(
                    string: title, attributes: [.font: Self.titleFont, .foregroundColor: ink]),
                tile.minX + 16, top)
        }
        let date = NSAttributedString(
            string: nav.text,
            attributes: [
                .font: Self.dateFont,
                .foregroundColor: failed && !nav.titled ? color(0xffa7a0) : NSColor.white,
            ])
        put(date, nav.date.midX - date.size().width / 2, top)
        for (rect, side, alpha) in [
            (nav.previous, CGFloat(-1), 0.9), (nav.next, 1, shown == nil ? 0.28 : 0.9),
        ] {
            let arrow = NSBezierPath()
            arrow.move(to: NSPoint(x: rect.midX - side * 2, y: top + 4.2))
            arrow.line(to: NSPoint(x: rect.midX + side * 2.2, y: top))
            arrow.line(to: NSPoint(x: rect.midX - side * 2, y: top - 4.2))
            arrow.lineWidth = 1.8
            arrow.lineCapStyle = .round
            arrow.lineJoinStyle = .round
            color(0xffffff, alpha).setStroke()
            arrow.stroke()
        }
        pill(
            NSRect(x: tile.minX + 15, y: tile.maxY - 33.8, width: tile.width - 30, height: 0.8), 0.4,
            color(0xffffff, 0.25))

        guard shown == nil || !sections.isEmpty else {
            let hint = text("이날 적은 일이 없습니다", .systemFont(ofSize: 12, weight: .medium), 0.7)
            put(hint, tile.midX - hint.size().width / 2, tile.minY + (tile.height - 33) / 2)
            return
        }
        drawLines()
        if shown == nil { drawPlus() }
    }

    private func drawPlus() {
        pill(plus, 14, color(0xffffff, composing ? 0.3 : 0.18))
        pill(NSRect(x: plus.midX - 5.5, y: plus.midY - 0.9, width: 11, height: 1.8), 0.9, .white)
        pill(NSRect(x: plus.midX - 0.9, y: plus.midY - 5.5, width: 1.8, height: 11), 0.9, .white)
    }

    private func drawLines() {
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        context.clip(to: viewport)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        func row(_ text: String, _ alpha: CGFloat, _ line: Line) {
            let title = NSAttributedString(
                string: text,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 12, weight: .medium), .paragraphStyle: style,
                    .foregroundColor: color(0xffffff, alpha),
                ])
            let height = ceil(title.size().height)
            // Titles end before the plus button.
            let beside = shown == nil && !composing && line.rect.minY < plus.maxY
            title.draw(
                in: NSRect(
                    x: tile.minX + 37, y: line.rect.midY - height / 2,
                    width: max(20, tile.width - (beside ? 82 : 52)),
                    height: height))
        }
        for line in lines() where line.rect.intersects(viewport) {
            let y = line.rect.midY
            switch line.kind {
            case .item(let item, let group):
                let done = item.done != nil
                CatMark.draw(
                    done, Self.tint(group, in: list), at: NSPoint(x: tile.minX + 23, y: y), size: 17)
                row(item.title, done ? 0.55 : 1, line)
            case .heading(let group):
                let (box, name) = heading(group, line)
                pill(box, 10.5, color(0xffffff, 0.13))
                let height = ceil(name.size().height)
                name.draw(
                    in: NSRect(x: box.minX + 10, y: y - height / 2, width: box.width - 19, height: height))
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
    private(set) lazy var picker = DayPicker { [unowned self] in show(day: $0) }
    private var opened = false
    private let writer = WritingPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

    init() {
        var file: URL?
        if !testing {
            file = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support")
                .appendingPathComponent(Bundle.main.bundleIdentifier! + "/today.json")
        }
        store = TodoStore(file: file)
        super.init(TodoCard(), title: "To do list", on: writer)
        writer.stop = { [weak self] in self?.stopWriting() }
        view.composer.stop = { [weak self] in self?.stopWriting() }
        view.composer.submit = { [weak self] in self?.add($0, to: $1) }
        // A click anywhere else puts the text box away. An unfinished text is kept.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: writer, queue: nil
        ) { [weak self] _ in self?.stopWriting() }
        store.changed = { [weak self] in self?.reload() }
        view.clicked = { [weak self] target in
            switch target {
            case .item(let id): self?.store.change { $0.toggle(id) }
            case .open: self.map { $0.view.composing ? $0.stopWriting() : $0.open() }
            case .previous: self?.step(-1)
            case .next: self?.step(1)
            case .pick: self?.pick()
            case .write: self?.write()
            }
            if target != .pick { self?.picker.close() }
        }
        reload()
    }

    /// Shows an earlier day, or today for any other date.
    func show(day: Date) {
        let calendar = Calendar.autoupdatingCurrent
        let start = calendar.startOfDay(for: day)
        view.shown = start < calendar.startOfDay(for: view.day) ? start : nil
        if view.shown != nil { stopWriting() }
        if opened { window.day = view.shown }
    }

    private func step(_ days: Int) {
        guard
            let day = Calendar.autoupdatingCurrent.date(
                byAdding: .day, value: days, to: view.shown ?? view.day)
        else { return }
        show(day: day)
    }

    private func write() {
        guard view.composing else { return startWriting() }
        if view.composer.blank { stopWriting() } else { view.composer.finish() }
    }

    /// Starts with the category of the last item.
    private func startWriting() {
        show(day: view.day)
        let list = store.list
        if view.composer.blank || view.composer.chosen == nil {
            view.composer.choose((list.group(list.items.last?.group) ?? list.groups.first)?.id)
        }
        view.composing = true
        writer.writing = true
        writer.makeKey()
        view.composer.focus()
    }

    private func stopWriting() {
        guard view.composing else { return }
        view.composing = false
        writer.makeFirstResponder(nil)
        writer.writing = false
        // The keyboard goes back to the window that had it.
        if writer.isKeyWindow, writer.isVisible {
            writer.orderOut(nil)
            writer.orderFrontRegardless()
        }
    }

    private func add(_ title: String, to group: UUID?) {
        var added: UUID?
        store.change { added = $0.add(title, to: group) }
        if let added { view.reveal(added) }
    }

    private func pick() {
        if picker.isVisible { return picker.close() }
        let date = panel.convertToScreen(view.convert(view.navigation().date, to: nil))
        picker.open(under: date, shown: view.shown ?? view.day, today: view.day, days: store.list.days())
    }

    private func reload() {
        view.list = store.list
        view.failed = store.failed
        if opened { window.fill() }
    }

    func open(_ group: UUID? = nil) {
        opened = true
        window.added = { [weak self] in self.map { $0.show(day: $0.view.day) } }
        window.day = view.shown
        window.open(group)
    }

    func addGroup() {
        open()
        window.newGroup()
    }

    /// A new day starts with an empty list.
    func refreshDay(_ now: Date = Date()) {
        guard !Calendar.autoupdatingCurrent.isDate(now, inSameDayAs: view.day) else { return }
        view.day = now
        view.shown = nil
        picker.close()
        if opened {
            window.day = nil
            window.fill()
        }
    }

    /// Save a title that is still being edited.
    func finish() { if opened { window.commit() } }
}

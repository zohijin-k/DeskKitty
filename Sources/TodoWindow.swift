import Cocoa

final class SoftButton: NSButton {
    enum Face {
        case text(String, NSColor)
        case symbol(String, CGFloat)
        case mark(Bool, Int)
        case swatch(Int, Bool)
        case day(Int, today: Bool, chosen: Bool, written: Bool)
    }
    var face = Face.text("", .white) { didSet { needsDisplay = true } }
    var fill: CGFloat = 0
    var tint = 0xffffff { didSet { needsDisplay = true } }
    var radius: CGFloat = 9
    var handler: () -> Void = {}
    private var hovering = false { didSet { needsDisplay = true } }

    init(_ face: Face, name: String, fill: CGFloat = 0, _ handler: @escaping () -> Void) {
        self.face = face
        self.fill = fill
        self.handler = handler
        super.init(frame: .zero)
        title = ""
        font = Self.font
        isBordered = false
        toolTip = name
        setAccessibilityLabel(name)
        target = self
        action = #selector(press)
    }
    required init?(coder: NSCoder) { nil }
    @objc private func press() { handler() }

    static let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
    static func width(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width) + 24
    }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(
            NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { pill(bounds, min(radius, bounds.height / 2), .black) }

    override func draw(_ rect: NSRect) {
        if !isEnabled { NSGraphicsContext.current!.cgContext.setAlpha(0.4) }
        let shape = min(radius, bounds.height / 2)
        let alpha = min(1, fill + (isHighlighted ? 0.18 : (hovering ? 0.1 : 0)))
        if alpha > 0 { pill(bounds, shape, color(tint, alpha)) }
        if fill > 0.5, isHighlighted { pill(bounds, shape, color(0x131424, 0.2)) }
        switch face {
        case .text(let value, let ink):
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byTruncatingTail
            let text = NSAttributedString(
                string: value, attributes: [.font: font!, .foregroundColor: ink, .paragraphStyle: style])
            let height = ceil(text.size().height)
            text.draw(
                in: NSRect(x: 8, y: bounds.midY - height / 2, width: bounds.width - 16, height: height))
        case .symbol(let name, let size):
            guard
                let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(
                        NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
                            .applying(.init(paletteColors: [color(0xffffff, 0.86)])))
            else { return }
            icon.draw(
                in: NSRect(
                    x: bounds.midX - icon.size.width / 2, y: bounds.midY - icon.size.height / 2,
                    width: icon.size.width, height: icon.size.height),
                from: .zero, operation: .sourceOver, fraction: isEnabled ? 1 : 0.4)
        case .mark(let done, let tint):
            CatMark.draw(done, tint, at: NSPoint(x: bounds.midX, y: bounds.midY), size: 18)
        case .swatch(let tint, let chosen):
            CatMark.draw(
                true, tint, at: NSPoint(x: bounds.midX, y: bounds.midY), size: chosen ? 38 : 28, check: chosen
            )
        case .day(let number, let today, let chosen, let written):
            let center = NSPoint(x: bounds.midX, y: bounds.midY + 2)
            if today { CatMark.head(at: center, height: 25, color(0xffffff, 0.29)) }
            if chosen && !today {
                let ring = NSBezierPath(
                    roundedRect: bounds.insetBy(dx: 1.5, dy: 1), xRadius: 9, yRadius: 9)
                ring.lineWidth = 1.4
                color(0xffffff, 0.85).setStroke()
                ring.stroke()
            }
            let text = NSAttributedString(
                string: "\(number)",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 13, weight: today || chosen ? .bold : .medium),
                    .foregroundColor: NSColor.white,
                ])
            text.draw(
                at: NSPoint(x: center.x - text.size().width / 2, y: center.y - text.size().height / 2))
            if written {
                pill(NSRect(x: bounds.midX - 2, y: 3.5, width: 4, height: 4), 2, color(0xffffff, 0.95))
            }
        }
    }
}

final class TitleField: NSTextField {
    var item = UUID()
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

class TodoPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    /// The app has no visible menu bar, so the usual shortcuts are handled here.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        // With a Korean layout only `characters` holds the Latin letter.
        guard flags == .command, let key = event.characters?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        let actions = [
            "x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)),
            "a": #selector(NSText.selectAll(_:)), "z": Selector(("undo:")),
        ]
        if key == "w" {
            performClose(nil)
            return true
        }
        if let action = actions[key], let editor = firstResponder as? NSText,
            NSApp.sendAction(action, to: editor.responds(to: action) ? editor : nil, from: self)
        {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// Edits today's list. Every change is saved at once.
final class TodoWindow: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    static let width: CGFloat = 420
    let panel: NSPanel
    private let store: TodoStore
    private let beside: () -> NSRect
    private let detail = NSTextField(labelWithString: "")
    let input = NSTextField()
    let rows: NSView = FlippedView()
    private let scroll = NSScrollView()
    private lazy var category = SoftButton(.text("", .white), name: "추가할 분류", fill: 0.1) { [weak self] in
        self?.chooseCategory()
    }
    private lazy var create = SoftButton(.text("＋ 분류 추가", .white), name: "분류 추가", fill: 0.12) {
        [weak self] in self?.newGroup()
    }
    private lazy var submit = SoftButton(.text("추가", .white), name: "할 일 추가", fill: 0.32) { [weak self] in
        self?.add()
    }
    private(set) var target: UUID?
    /// An earlier day to show in place of today.
    var day: Date? {
        didSet {
            guard day != oldValue else { return }
            picker.close()
            fill()
        }
    }
    private var moving: UUID?
    private(set) lazy var picker = DayPicker("오늘로 옮기기") { [weak self] day in
        guard let id = self?.moving else { return }
        self?.change { $0.move(id, to: day) }
    }
    /// New items belong to today, so the list goes back to it.
    var added: () -> Void = {}
    private var showPast = false
    private var filling = false

    init(_ store: TodoStore, beside: @escaping () -> NSRect) {
        self.store = store
        self.beside = beside
        panel = TodoPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 520),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered,
            defer: false)
        super.init()
        panel.title = "To do list"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentMinSize = NSSize(width: Self.width, height: 280)
        panel.contentMaxSize = NSSize(width: Self.width, height: 2000)
        for kind in [NSWindow.ButtonType.miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(kind)?.isHidden = true
        }
        panel.delegate = self
        build()
        fill()
    }

    private func build() {
        let glass = NSVisualEffectView()
        glass.material = .hudWindow
        glass.state = .active
        panel.contentView = glass
        let page = FlippedView(frame: glass.bounds)
        page.autoresizingMask = [.width, .height]
        glass.addSubview(page)

        let title = NSTextField(labelWithString: "To do list")
        title.font = .systemFont(ofSize: 18, weight: .bold)
        title.textColor = .white
        title.sizeToFit()
        title.setFrameOrigin(NSPoint(x: 18, y: 36))
        page.addSubview(title)
        detail.font = .systemFont(ofSize: 12.5, weight: .medium)
        detail.lineBreakMode = .byTruncatingTail
        let start = title.frame.maxX + 8
        detail.frame = NSRect(x: start, y: 40, width: Self.width - start - 130, height: 17)
        page.addSubview(detail)
        create.frame = NSRect(x: Self.width - 16 - 104, y: 33, width: 104, height: 28)
        page.addSubview(create)

        input.font = .systemFont(ofSize: 14)
        input.bezelStyle = .roundedBezel
        input.placeholderString = "오늘 할 일을 적고 Return"
        input.setAccessibilityLabel("새 할 일")
        input.delegate = self
        input.cell?.sendsActionOnEndEditing = false
        input.target = self
        input.action = #selector(add)
        page.addSubview(input)
        page.addSubview(category)
        submit.tint = 0x78d5ff
        submit.frame = NSRect(x: Self.width - 16 - 54, y: 74, width: 54, height: 28)
        page.addSubview(submit)

        scroll.frame = NSRect(x: 0, y: 112, width: Self.width, height: page.bounds.height - 112)
        scroll.autoresizingMask = [.width, .height]
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = rows
        page.addSubview(scroll)
    }

    func open(_ group: UUID? = nil) {
        if let group { target = group } else if target == nil { target = store.list.groups.first?.id }
        if !panel.isVisible {
            let near = beside()
            let screen = NSScreen.screens.first { $0.frame.intersects(near) } ?? NSScreen.screens.first
            if let area = screen?.visibleFrame.insetBy(dx: 12, dy: 12) {
                var frame = panel.frame
                frame.size.height = min(max(frame.height, 280), area.height)
                let left = near.minX - frame.width - 14
                frame.origin.x = min(
                    max(area.minX, left >= area.minX ? left : near.maxX + 14), area.maxX - frame.width)
                frame.origin.y = min(max(area.minY, near.maxY - frame.height), area.maxY - frame.height)
                panel.setFrame(frame, display: false)
            }
        }
        fill()
        if !testing { NSApp.activate(ignoringOtherApps: true) }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(input)
    }

    // Editing

    private var editedTitle: TitleField? { (panel.firstResponder as? NSText)?.delegate as? TitleField }

    /// End the editing of a title, which saves it.
    func commit() { if editedTitle != nil { panel.makeFirstResponder(input) } }

    private func change(_ edit: (inout TodoList) -> Void) {
        commit()
        store.change(edit)
    }

    @objc private func add() {
        var added: UUID?
        let text = input.stringValue
        change { added = $0.add(text, to: target) }
        panel.makeFirstResponder(input)
        guard let added else { return }
        input.stringValue = ""
        self.added()
        for row in rows.subviews {
            guard let field = row as? TitleField, field.item == added else { continue }
            rows.scrollToVisible(field.frame.insetBy(dx: 0, dy: -8))
        }
    }

    func controlTextDidEndEditing(_ note: Notification) {
        guard let field = note.object as? TitleField else { return }
        let text = TodoList.clean(field.stringValue)
        guard let old = store.list.items.first(where: { $0.id == field.item })?.title, text != old else {
            return
        }
        guard !text.isEmpty else {
            field.stringValue = old
            return
        }
        let outer = filling
        filling = true  // AppKit still uses this field, so rebuild the rows afterwards.
        store.change { $0.edit(field.item) { $0.title = text } }
        filling = outer
        DispatchQueue.main.async { [weak self] in self?.fill() }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            if let field = control as? TitleField {
                field.abortEditing()
                field.stringValue =
                    store.list.items.first { $0.id == field.item }?.title ?? field.stringValue
                panel.makeFirstResponder(input)
            } else {
                panel.performClose(nil)
            }
            return true
        }
        if selector == #selector(NSResponder.insertNewline(_:)), control is TitleField {
            panel.makeFirstResponder(input)
            return true
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        commit()
        picker.close()
    }

    /// Asks for the new day of an item in a calendar under the button.
    private func move(_ id: UUID, under view: NSView) {
        guard let window = view.window else { return }
        let place = window.convertToScreen(view.convert(view.bounds, to: nil))
        commit()
        guard let item = store.list.items.first(where: { $0.id == id }) else { return }
        moving = id
        picker.open(under: place, shown: item.created, today: Date(), days: store.list.days())
    }

    // Categories

    private func pop(_ menu: NSMenu, under view: NSView) {
        menu.autoenablesItems = false
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: view)
    }

    private func choices(_ current: UUID?, _ pick: @escaping (UUID?) -> Void) -> [NSMenuItem] {
        let list = store.list
        return list.groups.map { group in Choice(group.name, group.id == current) { pick(group.id) } }
            + [Choice("분류 없음", list.group(current) == nil) { pick(nil) }]
    }

    private func aim(_ group: UUID?) {
        target = group
        showTarget()
        panel.makeFirstResponder(input)
    }

    private func chooseCategory() {
        let menu = NSMenu()
        choices(target) { [weak self] in self?.aim($0) }.forEach(menu.addItem)
        menu.addItem(.separator())
        menu.addItem(Choice("분류 추가…", false) { [weak self] in self?.newGroup() })
        pop(menu, under: category)
    }

    private func ask(_ group: TodoGroup?, _ done: @escaping (String, Int) -> Void) {
        commit()
        guard panel.attachedSheet == nil else { return }
        let sheet = TodoGroupSheet(
            title: group == nil ? "새 분류" : "분류 바꾸기", action: group == nil ? "추가" : "저장",
            name: group?.name ?? "", tint: group?.color ?? store.list.nextColor,
            problem: { [store] in store.list.problem(with: $0, for: group?.id) }, done: done)
        panel.beginSheet(sheet)
        sheet.makeFirstResponder(sheet.field)
    }

    func newGroup() {
        ask(nil) { [weak self] name, tint in self?.addGroup(name, tint) }
    }

    func addGroup(_ name: String, _ tint: Int? = nil) {
        var added: UUID?
        change { added = $0.addGroup(name, color: tint) }
        if let added { aim(added) }
    }

    func groupMenu(_ group: TodoGroup) -> NSMenu {
        let menu = NSMenu(title: group.name)
        let at = store.list.groups.firstIndex { $0.id == group.id } ?? 0
        func item(_ title: String, enabled: Bool = true, _ action: @escaping () -> Void) {
            let row = Choice(title, false, action)
            row.isEnabled = enabled
            menu.addItem(row)
        }
        item("이름과 색 바꾸기…") { [weak self] in
            self?.ask(group) { name, tint in
                self?.change {
                    $0.editGroup(group.id) {
                        $0.name = TodoList.clean(name, limit: TodoList.nameLength)
                        $0.color = tint
                    }
                }
            }
        }
        let colors = NSMenuItem(title: "색", action: nil, keyEquivalent: "")
        colors.submenu = NSMenu()
        for (name, value) in TodoList.palette {
            let row = Choice(name, value == group.color) { [weak self] in
                self?.change { $0.editGroup(group.id) { $0.color = value } }
            }
            row.image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) {
                pill($0, 6, color(value))
                return true
            }
            colors.submenu!.addItem(row)
        }
        menu.addItem(colors)
        item("위로", enabled: at > 0) { [weak self] in self?.change { $0.moveGroup(group.id, by: -1) } }
        item("아래로", enabled: at < store.list.groups.count - 1) { [weak self] in
            self?.change { $0.moveGroup(group.id, by: 1) }
        }
        menu.addItem(.separator())
        item("분류 삭제 (할 일은 남김)") { [weak self] in self?.change { $0.removeGroup(group.id) } }
        return menu
    }

    /// The day of an item, and its category while it is not finished.
    func itemMenu(_ item: TodoItem, under view: NSView) -> NSMenu {
        let menu = NSMenu(title: item.title)
        if !Calendar.autoupdatingCurrent.isDateInToday(item.created) {
            menu.addItem(
                Choice("오늘로 옮기기", false) { [weak self] in self?.change { $0.move(item.id, to: Date()) } })
        }
        menu.addItem(
            Choice("날짜 옮기기…", false) { [weak self, weak view] in
                if let view { self?.move(item.id, under: view) }
            })
        guard item.done == nil, !store.list.groups.isEmpty else { return menu }
        menu.addItem(.separator())
        choices(item.group) { [weak self] group in
            self?.change { $0.edit(item.id) { $0.group = group } }
        }.forEach(menu.addItem)
        return menu
    }

    // Rows

    private func showTarget() {
        let list = store.list
        if list.group(target) == nil { target = nil }
        let group = list.group(target)
        let name = group?.name ?? "분류 없음"
        category.isHidden = list.groups.isEmpty
        category.face = .text(name, color(group?.color ?? 0xffffff))
        category.setAccessibilityLabel("추가할 분류 " + name)
        let width = min(120, SoftButton.width(name))
        category.frame = NSRect(x: 16, y: 74, width: width, height: 28)
        let left = category.isHidden ? 16 : 16 + width + 6
        input.frame = NSRect(x: left, y: 75, width: Self.width - 16 - 54 - 6 - left, height: 26)
    }

    func fill(_ now: Date = Date()) {
        guard !filling else { return }
        filling = true
        defer { filling = false }
        commit()
        showTarget()
        let list = store.list
        let left = list.sections(now).flatMap(\.items).filter { $0.done == nil }.count
        detail.stringValue =
            store.failed
            ? "저장하지 못했습니다"
            : day.map { TodoCard.dayText($0, weekday: false) + "에 적은 일" }
                ?? TodoCard.dayText(now, weekday: false) + (left == 0 ? "" : " · \(left)개 남음")
        detail.textColor = store.failed ? color(0xffa7a0) : color(0xffffff, 0.7)
        detail.toolTip = store.failed ? "디스크 공간과 폴더 권한을 확인해 주세요." : nil

        for view in rows.subviews { view.removeFromSuperview() }
        var y: CGFloat = 2
        let sections = list.sections(on: day ?? now, now: now)
        if sections.isEmpty { note(&y) }
        for section in sections {
            if !list.groups.isEmpty { heading(section.group, &y) }
            let tint = TodoCard.tint(section.group, in: list)
            for item in section.items { row(item, tint, &y) }
        }
        if day == nil { past(list.past(now), &y) }
        rows.frame = NSRect(x: 0, y: 0, width: Self.width, height: y + 12)
    }

    private func note(_ y: inout CGFloat) {
        let label = NSTextField(
            wrappingLabelWithString: day != nil
                ? "이날 적은 일이 없습니다." : "오늘은 아직 적은 일이 없습니다.\n‘＋ 분류 추가’를 누르면 공부, 운동처럼 나눌 수 있습니다.")
        label.font = .systemFont(ofSize: 13)
        label.textColor = color(0xffffff, 0.7)
        label.frame = NSRect(x: 20, y: y + 10, width: Self.width - 40, height: 40)
        rows.addSubview(label)
        y += 60
    }

    private func heading(_ group: TodoGroup?, _ y: inout CGFloat) {
        y += 8
        let name = group?.name ?? "분류 없음"
        let width = min(250, SoftButton.width(name))
        let label = SoftButton(
            .text(name, color(group?.color ?? 0xd5d9e4)), name: group == nil ? name : name + "에 추가", fill: 0.1
        ) { [weak self] in self?.aim(group?.id) }
        label.frame = NSRect(x: 16, y: y, width: width, height: 26)
        rows.addSubview(label)
        if let group {
            let plus = SoftButton(.symbol("plus", 11), name: name + "에 추가") { [weak self] in
                self?.aim(group.id)
            }
            plus.frame = NSRect(x: label.frame.maxX + 4, y: y, width: 26, height: 26)
            rows.addSubview(plus)
            let more = SoftButton(.symbol("ellipsis", 13), name: name + " 분류 설정") {}
            more.handler = { [weak self, unowned more] in
                guard let self else { return }
                pop(groupMenu(group), under: more)
            }
            more.frame = NSRect(x: Self.width - 16 - 28, y: y, width: 28, height: 26)
            rows.addSubview(more)
        }
        y += 28
    }

    private func row(_ item: TodoItem, _ tint: Int, _ y: inout CGFloat) {
        let done = item.done != nil
        let field = TitleField(string: item.title)
        field.item = item.id
        field.font = .systemFont(ofSize: 13.5)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = color(0xffffff, done ? 0.55 : 1)
        field.lineBreakMode = .byWordWrapping
        field.usesSingleLineMode = false
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        field.setAccessibilityLabel("할 일 제목")
        field.delegate = self
        if done {
            field.isEditable = false
            field.attributedStringValue = NSAttributedString(
                string: item.title,
                attributes: [
                    .font: field.font!, .foregroundColor: field.textColor!,
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                ])
        }
        let width = Self.width - 50 - 16 - 28 - 28 - 4
        let height = ceil(
            field.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)).height)
        let line = max(32, height + 12)
        field.frame = NSRect(x: 50, y: y + (line - height) / 2, width: width, height: height)
        rows.addSubview(field)

        let mark = SoftButton(.mark(done, tint), name: item.title + (done ? " 완료 취소" : " 완료")) {
            [weak self] in
            self?.change { $0.toggle(item.id) }
        }
        mark.toolTip = done ? "완료 취소" : "완료"
        mark.frame = NSRect(x: 16, y: y + (line - 28) / 2, width: 28, height: 28)
        rows.addSubview(mark)
        let remove = SoftButton(.symbol("trash", 11.5), name: item.title + " 삭제") { [weak self] in
            self?.change { $0.items.removeAll { $0.id == item.id } }
        }
        remove.toolTip = "삭제"
        remove.frame = NSRect(x: Self.width - 16 - 28, y: y + (line - 26) / 2, width: 28, height: 26)
        rows.addSubview(remove)
        let more = SoftButton(.symbol("ellipsis", 12), name: item.title + " 날짜와 분류") {}
        more.toolTip = "날짜와 분류"
        more.handler = { [weak self, unowned more] in
            guard let self else { return }
            pop(itemMenu(item, under: more), under: more)
        }
        more.frame = remove.frame.offsetBy(dx: -28, dy: 0)
        rows.addSubview(more)
        y += line
    }

    private func past(_ items: [TodoItem], _ y: inout CGFloat) {
        guard !items.isEmpty else { return }
        y += 10
        let title = "지난날 완료한 일 \(items.count)개 " + (showPast ? "접기" : "보기")
        let fold = SoftButton(.text(title, color(0xffffff, 0.8)), name: title) { [weak self] in
            self?.showPast.toggle()
            self?.fill()
        }
        fold.frame = NSRect(x: 12, y: y, width: SoftButton.width(title), height: 26)
        rows.addSubview(fold)
        if showPast {
            let clear = SoftButton(.text("모두 지우기", color(0xffffff, 0.8)), name: "지난날 완료한 일 모두 지우기") {
                [weak self] in
                let old = Set(items.map(\.id))
                self?.change { $0.items.removeAll { old.contains($0.id) } }
            }
            let width = SoftButton.width("모두 지우기")
            clear.frame = NSRect(x: Self.width - 16 - width, y: y, width: width, height: 26)
            rows.addSubview(clear)
        }
        y += 30
        if showPast { for item in items.prefix(100) { row(item, 0xbabec7, &y) } }
    }
}

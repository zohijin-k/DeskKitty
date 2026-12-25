import Cocoa

/// The widget only takes the keyboard while an item is being written.
final class WritingPanel: TodoPanel {
    var writing = false
    var stop: () -> Void = {}
    override var canBecomeKey: Bool { writing }
    override func performClose(_ sender: Any?) { stop() }
    override func cancelOperation(_ sender: Any?) { stop() }
}

/// Writes items in the widget: the categories in a row and a text box below them.
final class TodoComposer: NSView, NSTextFieldDelegate {
    let field = NSTextField()
    private let chips = FlippedView()
    private let scroll = NSScrollView()
    private var groups = [TodoGroup]()
    private(set) var chosen: UUID?
    var submit: (String, UUID?) -> Void = { _, _ in }
    var stop: () -> Void = {}

    /// The room above the bottom edge of the card.
    var height: CGFloat { groups.isEmpty ? 46 : 76 }
    var blank: Bool { TodoList.clean(field.stringValue).isEmpty }
    private var box: NSRect { NSRect(x: 12, y: 10, width: max(40, bounds.width - 60), height: 28) }

    init() {
        super.init(frame: .zero)
        appearance = NSAppearance(named: .darkAqua)
        field.font = .systemFont(ofSize: 12.5, weight: .medium)
        field.textColor = .white
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.placeholderAttributedString = NSAttributedString(
            string: "할 일 적기",
            attributes: [.font: field.font!, .foregroundColor: color(0xffffff, 0.5)])
        field.setAccessibilityLabel("새 할 일")
        field.delegate = self
        addSubview(field)
        scroll.drawsBackground = false
        scroll.horizontalScrollElasticity = .none
        scroll.verticalScrollElasticity = .none
        scroll.documentView = chips
        addSubview(scroll)
    }
    required init?(coder: NSCoder) { nil }

    /// Clicks beside the controls belong to the card.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        let line = ceil(field.fittingSize.height)
        field.frame = NSRect(
            x: box.minX + 8, y: box.midY - line / 2, width: box.width - 16, height: line)
        scroll.frame = NSRect(x: 12, y: 44, width: max(0, bounds.width - 24), height: 24)
        showChosen()
    }

    override func draw(_ rect: NSRect) {
        pill(NSRect(x: 15, y: height - 1, width: bounds.width - 30, height: 0.8), 0.4, color(0xffffff, 0.25))
        pill(box, 14, color(0x131424, 0.34))
    }

    func update(_ list: TodoList) {
        guard groups != list.groups || chips.subviews.isEmpty else { return }
        groups = list.groups
        if !groups.contains(where: { $0.id == chosen }) { chosen = nil }
        scroll.isHidden = groups.isEmpty
        fill()
    }

    /// The cursor goes behind an unfinished text instead of selecting it.
    func focus() {
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectedRange = NSRange(
            location: (field.stringValue as NSString).length, length: 0)
    }

    /// Nil writes without a category.
    func choose(_ group: UUID?) {
        chosen = groups.contains { $0.id == group } ? group : nil
        fill()
    }

    private func fill() {
        for chip in chips.subviews { chip.removeFromSuperview() }
        var x: CGFloat = 0
        for group in groups {
            let on = group.id == chosen
            let chip = SoftButton(
                .text(group.name, color(on ? 0x1d2133 : group.color)), name: group.name, fill: on ? 0.9 : 0.12
            ) { [weak self] in
                guard let self else { return }
                choose(group.id == chosen ? nil : group.id)
                focus()
            }
            chip.toolTip = nil
            chip.setAccessibilityRole(.radioButton)
            chip.setAccessibilityValue(NSNumber(value: on))
            chip.radius = 12
            if on { chip.tint = group.color }
            chip.font = .systemFont(ofSize: 11.5, weight: .bold)
            chip.frame = NSRect(x: x, y: 0, width: min(150, SoftButton.width(group.name) - 4), height: 24)
            chips.addSubview(chip)
            x = chip.frame.maxX + 6
        }
        chips.frame = NSRect(x: 0, y: 0, width: max(0, x - 6), height: 24)
        showChosen()
        needsDisplay = true
    }

    private func showChosen() {
        guard let at = groups.firstIndex(where: { $0.id == chosen }), at < chips.subviews.count else {
            return
        }
        chips.scrollToVisible(chips.subviews[at].frame.insetBy(dx: -20, dy: 0))
    }

    func finish() {
        guard !blank else { return }
        submit(field.stringValue, chosen)
        // A syllable that is still being composed is already in the text.
        (field.currentEditor() as? NSTextView)?.inputContext?.discardMarkedText()
        field.stringValue = ""
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        func next(_ step: Int) {
            guard !groups.isEmpty else { return }
            let at = groups.firstIndex { $0.id == chosen } ?? (step > 0 ? -1 : 0)
            choose(groups[(at + step + groups.count) % groups.count].id)
        }
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): finish()
        case #selector(NSResponder.cancelOperation(_:)): stop()
        case #selector(NSResponder.insertTab(_:)): next(1)
        case #selector(NSResponder.insertBacktab(_:)): next(-1)
        default: return false
        }
        return true
    }
}

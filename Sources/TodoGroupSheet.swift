import Cocoa

/// The text box of the sheet. A click anywhere in it starts typing.
private final class NameBox: NSView {
    let field = NSTextField()
    var tint = 0xffffff { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        field.font = .systemFont(ofSize: 15, weight: .semibold)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.placeholderString = "예: 학교 공부, 운동, 장보기"
        field.setAccessibilityLabel("분류 이름")
        let height = ceil(field.fittingSize.height)
        field.frame = NSRect(x: 14, y: (frame.height - height) / 2, width: frame.width - 28, height: height)
        addSubview(field)
    }
    required init?(coder: NSCoder) { nil }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .iBeam) }
    override func draw(_ rect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: 12, yRadius: 12)
        color(0x131424, 0.3).setFill()
        shape.fill()
        color(tint, 0.7).setStroke()
        shape.lineWidth = 1.5
        shape.stroke()
    }
}

/// Asks for the name and the color of a category on top of the to-do window.
final class TodoGroupSheet: TodoPanel, NSTextFieldDelegate {
    private static let size = NSSize(width: 360, height: 248)
    private let problem: (String) -> String?
    private let done: (String, Int) -> Void
    private let box = NameBox(frame: NSRect(x: 16, y: 48, width: 328, height: 48))
    private let warning = NSTextField(labelWithString: "")
    private var swatches = [SoftButton]()
    private var submit: SoftButton!
    private(set) var tint: Int
    var field: NSTextField { box.field }

    /// `problem` explains why a name cannot be used.
    init(
        title: String, action: String, name: String, tint: Int, problem: @escaping (String) -> String?,
        done: @escaping (String, Int) -> Void
    ) {
        self.tint = tint
        self.problem = problem
        self.done = done
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled, .fullSizeContentView],
            backing: .buffered, defer: false)
        self.title = title
        appearance = NSAppearance(named: .darkAqua)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        preventsApplicationTerminationWhenModal = false

        let glass = NSVisualEffectView()
        glass.material = .hudWindow
        glass.state = .active
        contentView = glass
        let page = FlippedView(frame: NSRect(origin: .zero, size: Self.size))
        glass.addSubview(page)

        let heading = NSTextField(labelWithString: title)
        heading.font = .systemFont(ofSize: 17, weight: .bold)
        heading.textColor = .white
        heading.sizeToFit()
        heading.setFrameOrigin(NSPoint(x: 14, y: 16))
        page.addSubview(heading)
        warning.font = .systemFont(ofSize: 12, weight: .medium)
        warning.textColor = color(0xffa7a0)
        warning.alignment = .right
        warning.frame = NSRect(
            x: heading.frame.maxX + 8, y: 20, width: 346 - heading.frame.maxX - 8, height: 16)
        page.addSubview(warning)

        field.stringValue = name
        field.delegate = self
        page.addSubview(box)

        for (i, entry) in TodoList.palette.enumerated() {
            let swatch = SoftButton(.swatch(entry.1, false), name: entry.0) { [weak self] in
                self?.pick(entry.1)
            }
            swatch.setAccessibilityRole(.radioButton)
            swatch.frame = NSRect(x: 30 + 50 * CGFloat(i) - 24, y: 120, width: 48, height: 40)
            page.addSubview(swatch)
            swatches.append(swatch)
        }

        let cancel = SoftButton(.text("취소", .white), name: "취소", fill: 0.12) { [weak self] in
            self?.performClose(nil)
        }
        submit = SoftButton(.text(action, color(0x1d2133)), name: action, fill: 0.92) { [weak self] in
            self?.finish()
        }
        for (button, x) in [(cancel, 16), (submit!, 184)] {
            button.toolTip = nil
            button.radius = 12
            button.font = .systemFont(ofSize: 14, weight: .bold)
            button.frame = NSRect(x: x, y: 184, width: 160, height: 48)
            page.addSubview(button)
        }
        pick(tint)
        checkName()
        initialFirstResponder = field
        recalculateKeyViewLoop()
    }

    func pick(_ value: Int) {
        tint = value
        for (swatch, entry) in zip(swatches, TodoList.palette) {
            swatch.face = .swatch(entry.1, entry.1 == value)
            swatch.setAccessibilityValue(NSNumber(value: entry.1 == value))
        }
        box.tint = value
        submit.tint = value
        // The name is typed in the color it will have in the list.
        field.textColor = color(value)
        (field.currentEditor() as? NSTextView)?.textColor = color(value)
    }

    private var blank: Bool { TodoList.clean(field.stringValue).isEmpty }

    private func checkName() {
        let text = blank ? "" : problem(field.stringValue) ?? ""
        if !text.isEmpty, text != warning.stringValue {
            NSAccessibility.post(
                element: self, notification: .announcementRequested, userInfo: [.announcement: text])
        }
        warning.stringValue = text
        submit.isEnabled = !blank && text.isEmpty
    }

    func finish() {
        checkName()
        guard submit.isEnabled else { return }
        close(then: { [done, tint, name = field.stringValue] in done(name, tint) })
    }

    override func performClose(_ sender: Any?) { close(then: {}) }

    private func close(then next: () -> Void) {
        guard let parent = sheetParent else { return }
        parent.endSheet(self)
        orderOut(nil)
        parent.makeKeyAndOrderFront(nil)
        next()
    }

    override func cancelOperation(_ sender: Any?) { performClose(sender) }
    /// Return also works while a color has the keyboard focus.
    override func keyDown(with event: NSEvent) {
        if [36, 76].contains(event.keyCode) { finish() } else { super.keyDown(with: event) }
    }

    func controlTextDidChange(_ note: Notification) {
        // Letters that are still being composed must not be cut.
        if let editor = field.currentEditor() as? NSTextView, !editor.hasMarkedText(),
            field.stringValue.count > TodoList.nameLength
        {
            field.stringValue = String(field.stringValue.prefix(TodoList.nameLength))
        }
        checkName()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): finish()
        case #selector(NSResponder.cancelOperation(_:)): performClose(nil)
        default: return false
        }
        return true
    }
}

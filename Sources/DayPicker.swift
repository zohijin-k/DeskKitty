import Cocoa

/// A small month calendar for the to-do widget. Days with written items have a dot.
final class DayPicker: TodoPanel, NSWindowDelegate {
    /// The height follows the number of weeks.
    private static let size = NSSize(width: 268, height: 284)
    private let picked: (Date) -> Void
    private let action: String
    private let page = FlippedView(frame: NSRect(origin: .zero, size: size))
    private var calendar: Calendar { .autoupdatingCurrent }
    private var month = Date()
    private var shown = Date()
    private var today = Date()
    private var days = Set<Date>()
    private var closing = false

    /// `action` names the button for today.
    init(_ action: String = "오늘로 가기", _ picked: @escaping (Date) -> Void) {
        self.picked = picked
        self.action = action
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        title = "날짜 고르기"
        appearance = NSAppearance(named: .darkAqua)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let glass = NSVisualEffectView(frame: page.frame)
        glass.material = .hudWindow
        glass.state = .active
        let mask = NSImage(size: NSSize(width: 36, height: 36), flipped: false) { r in
            pill(r, 17, .black)
            return true
        }
        mask.capInsets = NSEdgeInsets(top: 17, left: 17, bottom: 17, right: 17)
        mask.resizingMode = .stretch
        glass.maskImage = mask
        contentView = glass
        glass.addSubview(page)
        delegate = self
    }

    func open(under date: NSRect, shown: Date, today: Date, days: Set<Date>) {
        self.shown = shown
        self.today = today
        self.days = days
        month = shown
        fill()
        var origin = NSPoint(x: date.midX - Self.size.width / 2, y: date.minY - frame.height - 4)
        let screen = NSScreen.screens.first { $0.frame.intersects(date) } ?? NSScreen.screens.first
        if let area = screen?.visibleFrame.insetBy(dx: 8, dy: 8) {
            if origin.y < area.minY { origin.y = date.maxY + 4 }
            origin.x = min(max(area.minX, origin.x), area.maxX - Self.size.width)
            origin.y = min(max(area.minY, origin.y), area.maxY - frame.height)
        }
        setFrameOrigin(origin)
        makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) { close() }
    override func close() {
        guard isVisible, !closing else { return }
        closing = true
        super.close()
        closing = false
    }
    override func cancelOperation(_ sender: Any?) { close() }
    override func performClose(_ sender: Any?) { close() }

    func move(_ months: Int) {
        month = calendar.date(byAdding: .month, value: months, to: month) ?? month
        fill()
    }

    private func choose(_ day: Date) {
        close()
        picked(day)
    }

    private func fill() {
        for view in page.subviews { view.removeFromSuperview() }
        let first = calendar.dateInterval(of: .month, for: month)!.start
        let parts = calendar.dateComponents([.year, .month], from: first)
        label("\(parts.year!)년 \(parts.month!)월", 15, .bold, 1, NSRect(x: 18, y: 15, width: 120, height: 20))

        let now = SoftButton(.text("오늘", .white), name: action, fill: 0.12) { [weak self] in
            self.map { $0.choose($0.today) }
        }
        now.frame = NSRect(x: 142, y: 12, width: 48, height: 26)
        let back = SoftButton(.symbol("chevron.left", 12), name: "이전 달") { [weak self] in self?.move(-1) }
        back.frame = NSRect(x: 196, y: 12, width: 28, height: 26)
        let next = SoftButton(.symbol("chevron.right", 12), name: "다음 달") { [weak self] in self?.move(1) }
        next.frame = NSRect(x: 226, y: 12, width: 28, height: 26)
        next.isEnabled = !calendar.isDate(month, equalTo: today, toGranularity: .month)
        for button in [now, back, next] { page.addSubview(button) }

        let cell = NSSize(width: 34, height: 34)
        let left = (Self.size.width - 7 * cell.width) / 2
        for i in 0..<7 {
            label(
                dayNames[i], 11, .medium, 0.6,
                NSRect(x: left + CGFloat(i) * cell.width, y: 48, width: cell.width, height: 15), center: true)
        }
        let lead = calendar.component(.weekday, from: first) - 1
        let end = calendar.startOfDay(for: today)
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        // The top edge stays in place, so the arrows do not move.
        let height = 68 + CGFloat((lead + count + 6) / 7) * cell.height + 12
        setFrame(
            NSRect(x: frame.minX, y: frame.maxY - height, width: Self.size.width, height: height),
            display: true)
        page.frame = NSRect(x: 0, y: 0, width: Self.size.width, height: height)
        invalidateShadow()
        for number in 1...count {
            let day = calendar.date(byAdding: .day, value: number - 1, to: first)!
            let current = calendar.isDate(day, inSameDayAs: today)
            let written = days.contains(calendar.startOfDay(for: day))
            let button = SoftButton(
                .day(
                    number, today: current, chosen: calendar.isDate(day, inSameDayAs: shown), written: written
                ),
                name: "\(parts.month!)월 \(number)일" + (current ? ", 오늘" : "") + (written ? ", 적은 일 있음" : "")
            ) { [weak self] in self?.choose(day) }
            button.toolTip = nil
            button.isEnabled = day <= end
            let at = lead + number - 1
            button.frame = NSRect(
                x: left + CGFloat(at % 7) * cell.width, y: 68 + CGFloat(at / 7) * cell.height,
                width: cell.width, height: cell.height)
            page.addSubview(button)
        }
    }

    private func label(
        _ text: String, _ size: CGFloat, _ weight: NSFont.Weight, _ alpha: CGFloat, _ frame: NSRect,
        center: Bool = false
    ) {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color(0xffffff, alpha)
        label.alignment = center ? .center : .left
        label.frame = frame
        page.addSubview(label)
    }
}

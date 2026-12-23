import Cocoa

private final class FocusButton: NSButton {
    var symbol = "" { didSet { if symbol != oldValue { needsDisplay = true } } }
    var filled = false
    private var hovering = false { didSet { needsDisplay = true } }

    // NSButton is flipped by default, which draws the symbols upside down.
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

    override func draw(_ rect: NSRect) {
        let alpha = (filled ? 0.18 : 0) + (isHighlighted ? 0.2 : (hovering ? 0.12 : 0))
        if alpha > 0 { pill(bounds, bounds.width / 2, color(0xffffff, alpha)) }
        let size = bounds.width * (filled ? 0.42 : 0.45)
        let style = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
            .applying(.init(paletteColors: [.white]))
        guard
            let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(style)
        else { return }
        icon.draw(
            in: NSRect(
                x: bounds.midX - icon.size.width / 2, y: bounds.midY - icon.size.height / 2,
                width: icon.size.width, height: icon.size.height))
    }
}

enum FocusChime: String, CaseIterable {
    case rest = "Glass"
    case focus = "Ping"
    static let key = "focusSound"
    private static var playing: NSSound?

    func play() {
        Self.playing?.stop()
        Self.playing = NSSound(named: rawValue)
        Self.playing?.play()
    }
}

final class FocusView: NSView {
    static let reference = NSSize(width: 264, height: 84)
    private(set) var session = FocusSession()
    private var shown = ""
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    /// A hidden widget stays silent.
    var chime: (FocusChime) -> Void = { sound in
        if !testing && prefs.bool(forKey: "focusOn") && prefs.bool(forKey: FocusChime.key) {
            sound.play()
        }
    }
    private let restart = FocusButton()
    private let play = FocusButton()
    private let skip = FocusButton()
    var tile: NSRect { bounds.insetBy(dx: 8, dy: 4) }
    private var scale: CGFloat {
        min(tile.width / Self.reference.width, tile.height / Self.reference.height)
    }

    init() {
        super.init(
            frame: NSRect(
                x: 0, y: 0, width: Self.reference.width + 16, height: Self.reference.height + 8))
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("포모도로")
        play.filled = true
        for (button, symbol, name, action) in [
            (restart, "arrow.counterclockwise", "현재 구간 처음부터", #selector(restartPeriod)),
            (play, "play.fill", "시작", #selector(togglePeriod)),
            (skip, "forward.end.fill", "다음 구간", #selector(skipPeriod)),
        ] {
            button.symbol = symbol
            button.title = ""
            button.isBordered = false
            button.toolTip = name
            button.setAccessibilityLabel(name)
            button.target = self
            button.action = action
            addSubview(button)
        }
        update()
    }
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        var x = tile.maxX - 14 * scale
        for (button, size) in [(skip, 30.0), (play, 36.0), (restart, 30.0)] {
            let side = size * scale
            button.frame = NSRect(x: x - side, y: tile.midY - side / 2, width: side, height: side)
            x -= side + 4 * scale
        }
    }

    @objc private func restartPeriod() { change { $0.restart() } }
    @objc private func togglePeriod() { change { $0.toggle() } }
    @objc private func skipPeriod() { change { $0.skip() } }
    private func change(_ edit: (inout FocusSession) -> Void) {
        update()  // Finish an elapsed period before applying the click.
        edit(&session)
        update()
    }

    private func update(_ now: Date = Date()) {
        if session.advance(now) { chime(session.resting ? .rest : .focus) }
        if session.running, timer == nil {
            let ticker = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.update() }
            ticker.tolerance = 0.05
            RunLoop.main.add(ticker, forMode: .common)
            timer = ticker
            // App Nap would delay the sound while other windows cover the desktop.
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Pomodoro timer")
        } else if !session.running {
            timer?.invalidate()
            timer = nil
            activity.map(ProcessInfo.processInfo.endActivity)
            activity = nil
        }
        play.symbol = session.running ? "pause.fill" : "play.fill"
        if play.toolTip != session.action {
            play.toolTip = session.action
            play.setAccessibilityLabel(session.action)
        }
        let text = "\(session.label) \(session.round) / 4, \(session.clock)"
        guard text != shown else { return }
        shown = text
        setAccessibilityValue(text)
        needsDisplay = true
    }

    override func draw(_ rect: NSRect) {
        let shape = NSBezierPath(roundedRect: tile.insetBy(dx: 0.5, dy: 0.5), xRadius: 17, yRadius: 17)
        NSGradient(starting: color(0xffffff, 0.11), ending: color(0x111627, 0.18))!
            .draw(in: shape, angle: 290)
        color(0xffffff, 0.27).setStroke()
        shape.lineWidth = 0.8
        shape.stroke()

        let k = scale
        func text(
            _ value: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight,
            _ tint: NSColor
        ) -> CGFloat {
            let base = NSFont.monospacedDigitSystemFont(ofSize: size * k, weight: weight)
            let font =
                base.fontDescriptor.withDesign(.rounded)
                .flatMap { NSFont(descriptor: $0, size: size * k) } ?? base
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: tint]
            let bounds = (value as NSString).size(withAttributes: attributes)
            (value as NSString).draw(
                at: NSPoint(x: x, y: y - bounds.height / 2), withAttributes: attributes)
            return bounds.width
        }
        let x = tile.minX + 20 * k
        let tint = color(session.resting ? 0xa7ffdb : 0xffbfab)
        let width = text(session.label, x, tile.midY + 20 * k, 12, .semibold, tint)
        _ = text(
            "\(session.round) / 4", x + width + 7 * k, tile.midY + 20 * k, 12, .semibold,
            color(0xffffff, 0.86))
        _ = text(session.clock, x - k, tile.midY - 9 * k, 36, .bold, .white)
    }
}

final class FocusWidget {
    let view = FocusView()
    let panel: NSPanel
    private let glass = NSVisualEffectView()

    init() {
        panel = NSPanel(
            contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.title = "포모도로"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        glass.material = .hudWindow
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.state = .active
        glass.blendingMode = .behindWindow
        glass.alphaValue = 0.57
        panel.contentView!.addSubview(glass)
        panel.contentView!.addSubview(view)
        resize(view.frame.size, force: true)
    }

    func resize(_ size: NSSize, force: Bool = false) {
        guard force || view.frame.size != size else { return }
        panel.setContentSize(size)
        view.frame = NSRect(origin: .zero, size: size)
        glass.frame = view.frame
        glass.maskImage = NSImage(size: size, flipped: false) { r in
            pill(r.insetBy(dx: 8, dy: 4), 17, .black)
            return true
        }
        view.needsLayout = true
        view.needsDisplay = true
        panel.invalidateShadow()
    }

    func show(_ visible: Bool) {
        if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }
}

#if DESKKITTY_TESTS
    extension FocusView {
        func checkControls() {
            layoutSubtreeIfNeeded()
            let buttons = [restart, play, skip]
            precondition(buttons.allSatisfy { tile.contains($0.frame) && $0.acceptsFirstMouse(for: nil) })
            play.performClick(nil)
            precondition(session.running && timer != nil && play.symbol == "pause.fill")
            play.performClick(nil)
            precondition(!session.running && timer == nil && play.symbol == "play.fill")
            skip.performClick(nil)
            precondition(session.label == "Break" && !session.running)
            restart.performClick(nil)
            for _ in 0..<7 { skip.performClick(nil) }
            precondition(session.step == 0 && !session.running)
            print("PASS focus widget buttons")

            let original = chime
            var heard = [FocusChime]()
            chime = { heard.append($0) }
            let start = Date()
            play.performClick(nil)
            update(start.addingTimeInterval(1490))
            precondition(heard.isEmpty && activity != nil)
            update(start.addingTimeInterval(1505))
            precondition(heard == [.rest] && session.label == "Break" && session.running)
            update(start.addingTimeInterval(1510))
            precondition(heard == [.rest])
            update(start.addingTimeInterval(1810))
            precondition(heard == [.rest, .focus] && !session.running && activity == nil)
            for _ in 0..<6 { skip.performClick(nil) }
            restart.performClick(nil)
            precondition(heard.count == 2 && session.step == 0)
            precondition(FocusChime.allCases.allSatisfy { NSSound(named: $0.rawValue) != nil })
            chime = original
            print("PASS one sound per finished period, silent skip and restart")
        }
    }
#endif

import Cocoa

private let promptBlue = color(0x78d5ff)
private let mono = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)

final class ConsolePanel: NSPanel {
    weak var ownerView: DeskConsole?
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let desk = ownerView, let field = firstResponder as? NSTextView,
            !field.hasMarkedText()
        {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if event.keyCode == 53 && desk.expanded {
                desk.collapse()
                return
            }
            if flags.contains(.control) && event.keyCode == 8 {
                desk.stop()
                return
            }
            if flags.contains(.command) {
                switch event.keyCode {
                case 36, 76:
                    guard !event.isARepeat else { return }
                    desk.toggle()
                    return
                case 0:
                    field.selectAll(nil)
                    return
                case 8:
                    field.copy(nil)
                    return
                case 9:
                    if field.isEditable { field.pasteAsPlainText(nil) }
                    return
                case 7:
                    if field.isEditable { field.cut(nil) }
                    return
                case 40:
                    desk.clear()
                    return
                case 45:
                    if !event.isARepeat { desk.addWindow() }
                    return
                case 13:
                    if !event.isARepeat { desk.closeWindow() }
                    return
                case 6:
                    if flags.contains(.shift) { field.undoManager?.redo() } else { field.undoManager?.undo() }
                    return
                default: break
                }
            }
        }
        super.sendEvent(event)
    }
}

private final class Prompt: NSTextView {
    weak var desk: DeskConsole?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }
    // Let the input method accept a marked syllable before treating Return as Run.
    override func keyDown(with event: NSEvent) {
        if !hasMarkedText() && (event.keyCode == 36 || event.keyCode == 76) {
            guard !event.isARepeat || event.modifierFlags.contains(.shift) else { return }
            if event.modifierFlags.contains(.shift) {
                insertNewline(nil)
            } else if event.modifierFlags.contains(.command) {
                desk?.toggle()
            } else {
                desk?.execute()
            }
            return
        }
        super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }
    override func draw(_ rect: R) {
        super.draw(rect)
        if string.isEmpty {
            ("Enter a command" as NSString).draw(
                at: P(x: 0, y: 0), withAttributes: [.font: mono, .foregroundColor: color(0xffffff, 0.62)])
        }
    }
}

private final class ConsoleFace: NSView {
    weak var desk: DeskConsole?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { desk?.focus() }
    override func layout() {
        super.layout()
        desk?.arrange()
    }

    override func draw(_ rect: R) {
        let b = bounds
        let shape = NSBezierPath(roundedRect: b.insetBy(dx: 0.5, dy: 0.5), xRadius: 17, yRadius: 17)
        NSGradient(starting: color(0xffffff, 0.11), ending: color(0x111627, 0.18))!.draw(
            in: shape, angle: 290)
        color(0xffffff, 0.27).setStroke()
        shape.lineWidth = 0.8
        shape.stroke()
        pill(R(x: 15, y: b.height - 39, width: b.width - 30, height: 0.7), 0.35, color(0xffffff, 0.22))
        pill(
            R(x: 16, y: 15, width: 6, height: 6), 3,
            desk?.busy == true ? color(0xffcb8a) : color(0xffffff, 0.63))
    }
}

final class DeskConsole: NSObject, NSTextViewDelegate {
    let panel = ConsolePanel(
        contentRect: R(x: 0, y: 0, width: 380, height: 178), styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
    private let base = NSView()
    private let glass = NSVisualEffectView()
    private let face = ConsoleFace()
    private let input = Prompt(), log = NSTextView()
    private let entry = NSScrollView(), scroll = NSScrollView()
    private let title = NSTextField(labelWithString: "")
    private let indicator = NSTextField(labelWithString: "❯")
    private let status = NSTextField(labelWithString: "zsh")
    private let hint = NSTextField(labelWithString: "⇧ ↵  줄바꿈      ↵  실행")
    private let zoom = NSButton(), launch = NSButton(), resetPath = NSButton(), erase = NSButton(),
        run = NSButton(), plus = NSButton(), cross = NSButton()
    var add: () -> Void = {}
    var close: () -> Void = {}
    private var several = false
    private var job: CommandJob?
    private var startDirectory: URL { Profile.terminalHome }
    private var directory = FileManager.default.homeDirectoryForCurrentUser
    private var canStart: Bool {
        var folder: ObjCBool = false
        return FileManager.default.fileExists(atPath: startDirectory.path, isDirectory: &folder)
            && folder.boolValue
    }
    private let deskLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    private(set) var expanded = false
    private(set) var compactFrame = R(x: 0, y: 0, width: 380, height: 178)
    var busy: Bool { job != nil }
    private var arranging = false

    init(_ name: String = "터미널") {
        super.init()
        if canStart { directory = startDirectory }
        panel.ownerView = self
        panel.title = name
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = deskLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        base.frame = R(origin: .zero, size: compactFrame.size)
        panel.contentView = base
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.alphaValue = 0.57
        for v in [glass, face] as [NSView] {
            v.frame = base.bounds
            v.autoresizingMask = [.width, .height]
            base.addSubview(v)
        }
        face.desk = self
        for (box, field) in [(scroll, log), (entry, input)] {
            box.drawsBackground = false
            box.borderType = .noBorder
            box.hasVerticalScroller = true
            box.scrollerStyle = .overlay
            box.autohidesScrollers = true
            field.isRichText = false
            field.drawsBackground = false
            field.isEditable = (field === input)
            field.isSelectable = true
            field.font = mono
            field.textColor = .white
            field.insertionPointColor = promptBlue
            field.isHorizontallyResizable = false
            field.isVerticallyResizable = true
            field.textContainerInset = .zero
            field.autoresizingMask = [.width]
            field.minSize = .zero
            field.maxSize = NSSize(width: 1_000_000, height: 1_000_000)
            field.textContainer?.lineFragmentPadding = 0
            field.textContainer?.widthTracksTextView = true
            field.textContainer?.lineBreakMode = .byCharWrapping
            field.isAutomaticQuoteSubstitutionEnabled = false
            field.isAutomaticDashSubstitutionEnabled = false
            field.isAutomaticTextReplacementEnabled = false
            field.isAutomaticSpellingCorrectionEnabled = false
            field.isContinuousSpellCheckingEnabled = false
            field.isAutomaticLinkDetectionEnabled = false
            box.documentView = field
            face.addSubview(box)
        }
        input.desk = self
        input.delegate = self
        input.allowsUndo = true
        input.setAccessibilityLabel("Enter a command")
        log.setAccessibilityLabel("실행 결과")
        for label in [title, indicator, status, hint] {
            label.textColor = color(0xffffff, 0.76)
            label.font = NSFont.systemFont(ofSize: 11, weight: .medium)
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byTruncatingMiddle
            face.addSubview(label)
        }
        title.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold)
        title.textColor = .white
        indicator.font = NSFont.systemFont(ofSize: 15, weight: .bold)
        indicator.textColor = promptBlue
        status.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        hint.alignment = .right
        for (button, action) in [
            (zoom, #selector(toggle)), (launch, #selector(openTerminal)),
            (resetPath, #selector(resetDirectory)), (erase, #selector(clear)), (run, #selector(submit)),
            (plus, #selector(addWindow)), (cross, #selector(closeWindow)),
        ] {
            button.isBordered = false
            button.imagePosition = .imageOnly
            button.target = self
            button.action = action
            button.contentTintColor = color(0xffffff, 0.82)
            button.refusesFirstResponder = true
            face.addSubview(button)
        }
        configure(launch, "terminal", "현재 폴더에서 macOS 터미널 열기")
        configure(resetPath, "arrow.clockwise", "시작 경로로 돌아가기")
        configure(erase, "eraser", "출력 지우기  ⌘K")
        configure(cross, "xmark", "이 터미널 닫기  ⌘W")
        setPeers(several: false, full: false)
        update()
        arrange()
    }

    @objc func addWindow() { add() }
    @objc func closeWindow() { close() }

    /// A single window has no close button. The menu hides the whole widget.
    func setPeers(several: Bool, full: Bool) {
        self.several = several
        plus.isEnabled = !full
        configure(plus, "plus", full ? "터미널은 4개까지 열 수 있습니다" : "새 터미널  ⌘N")
        arrange()
    }

    private func configure(_ button: NSButton, _ symbol: String, _ label: String) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    private func update() {
        title.stringValue = (directory.path as NSString).abbreviatingWithTildeInPath
        title.toolTip = directory.path
        resetPath.isEnabled = !busy
        configure(
            zoom, expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
            expanded ? "접기  Esc" : "크게 펼치기  ⌘↵")
        configure(run, busy ? "stop.circle.fill" : "return", busy ? "중지  ⌃C" : "실행  ↵")
        hint.stringValue = busy ? "⌃ C  중지" : "⇧ ↵  줄바꿈      ↵  실행"
        face.needsDisplay = true
    }

    func show(_ visible: Bool) {
        if visible {
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else {
            collapse()
            panel.orderOut(nil)
        }
    }

    func place(_ frame: R) {
        compactFrame = frame
        if expanded { expandFrame() } else { panel.setFrame(frame, display: true) }
        arrange()
    }

    func focus() {
        panel.makeKey()
        panel.makeFirstResponder(input)
    }

    private func expandFrame() {
        guard
            let region = DisplayLayout.region(
                for: compactFrame, screens: NSScreen.screens.map({ $0.visibleFrame }))
        else { return }
        let f = region.insetBy(dx: 22, dy: 22)
        let w = min(f.width, max(840, compactFrame.width))
        let h = min(f.height, max(510, compactFrame.height))
        panel.setFrame(
            R(x: round(f.midX - w / 2), y: round(f.midY - h / 2), width: w, height: h), display: true)
    }

    @objc func toggle() {
        if expanded {
            collapse()
            return
        }
        expanded = true
        panel.level = .normal
        expandFrame()
        panel.orderFrontRegardless()
        update()
        arrange()
        focus()
        input.scrollRangeToVisible(input.selectedRange())
    }

    func collapse() {
        guard expanded else { return }
        expanded = false
        panel.level = deskLevel
        panel.setFrame(compactFrame, display: true)
        update()
        arrange()
        input.scrollRangeToVisible(input.selectedRange())
    }

    /// A user-selected directory affects future commands only.
    func useStartDirectory() {
        guard !busy else { return }
        directory = startDirectory
        update()
    }

    @objc private func resetDirectory() {
        guard !busy else { return }
        guard canStart else {
            status.stringValue = "시작 폴더 없음"
            return
        }
        directory = startDirectory
        status.stringValue = "zsh"
        update()
        focus()
    }

    @objc private func openTerminal() {
        let app = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        NSWorkspace.shared.open(
            [directory], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()
        ) { [weak self] _, error in
            if let error {
                DispatchQueue.main.async { self?.append(error.localizedDescription + "\n", color(0xffaf99)) }
            }
        }
    }

    func textDidChange(_ notification: Notification) {
        arrange()
        input.needsDisplay = true
        input.scrollRangeToVisible(input.selectedRange())
    }

    func arrange() {
        guard !arranging else { return }
        arranging = true
        defer { arranging = false }
        let w = base.bounds.width
        let h = base.bounds.height
        if glass.maskImage?.size != base.bounds.size {
            glass.maskImage = NSImage(size: base.bounds.size, flipped: false) { r in
                pill(r, 17, .black)
                return true
            }
        }
        launch.frame = R(x: 10, y: h - 33, width: 27, height: 26)
        cross.isHidden = !several
        var x = w - 37
        for button in [cross, zoom, erase, resetPath, plus] where button !== cross || several {
            button.frame = R(x: x, y: h - 33, width: 26, height: 26)
            x -= 28
        }
        title.frame = R(x: 41, y: h - 29, width: x + 20 - 41, height: 17)
        status.frame = R(x: 28, y: 10, width: w - 169, height: 16)
        hint.frame = R(x: w - 146, y: 10, width: 130, height: 16)
        let width = max(100, w - 75)
        func fit(_ field: NSTextView, _ width: CGFloat) -> CGFloat {
            guard let tc = field.textContainer, let lm = field.layoutManager else { return 18 }
            field.setFrameSize(NSSize(width: width, height: max(18, field.frame.height)))
            tc.containerSize = NSSize(width: width, height: 1_000_000)
            lm.ensureLayout(for: tc)
            let height = max(18, ceil(max(lm.usedRect(for: tc).maxY, lm.extraLineFragmentRect.maxY)) + 2)
            field.setFrameSize(NSSize(width: width, height: height))
            return height
        }
        let available = h - 85
        let maxInput = log.string.isEmpty ? available : max(25, available * 0.55)
        let needed = fit(input, width)
        let height = needed <= maxInput ? needed : max(18, floor((maxInput - 2) / 16) * 16 + 2)
        let top = log.string.isEmpty ? h - 54 : 35 + height
        entry.frame = R(x: 35, y: top - height, width: width, height: height)
        indicator.frame = R(x: 15, y: top - 17, width: 18, height: 20)
        run.frame = R(x: w - 36, y: top - 20, width: 26, height: 24)
        scroll.isHidden = log.string.isEmpty
        if !scroll.isHidden {
            scroll.frame = R(x: 16, y: top + 7, width: w - 32, height: max(15, h - 56 - top))
            _ = fit(log, w - 32)
        }
    }

    private func append(_ s: String, _ tint: C = .white) {
        guard let store = log.textStorage else { return }
        store.append(NSAttributedString(string: s, attributes: [.font: mono, .foregroundColor: tint]))
        if store.length > 100000 {
            store.deleteCharacters(
                in: (store.string as NSString).rangeOfComposedCharacterSequences(
                    for: NSRange(location: 0, length: store.length - 80000)))
        }
        arrange()
        log.scrollToEndOfDocument(nil)
    }

    @objc func clear() {
        log.string = ""
        arrange()
        focus()
    }

    @objc private func submit() { if busy { stop() } else { execute() } }
    func stop() { job?.stop() }
    func execute() {
        guard !busy, !input.hasMarkedText() else { return }
        let code = input.string
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            focus()
            return
        }
        if code.utf8.count > 65536 {
            status.stringValue = "입력 64 KB 초과"
            return
        }
        input.string = ""
        input.undoManager?.removeAllActions()
        input.needsDisplay = true
        if trimmed == "clear" {
            clear()
            return
        }
        append("❯ ", promptBlue)
        append(code + "\n")
        let task = CommandJob()
        job = task
        status.stringValue = "zsh · 실행 중"
        update()
        focus()
        task.output = { [weak self] text in self?.append(text) }
        task.complete = { [weak self] code, url, cancelled in
            guard let self else { return }
            if let url { self.directory = url }
            self.job = nil
            if !self.log.string.hasSuffix("\n") && !self.log.string.isEmpty { self.append("\n") }
            self.status.stringValue = cancelled ? "중지됨" : (code == 0 ? "zsh" : "exit \(code)")
            self.update()
        }
        do { try task.start(code, in: directory) } catch {
            job = nil
            status.stringValue = "실행 실패"
            update()
            append(error.localizedDescription + "\n", color(0xffb6a2))
            directory = FileManager.default.homeDirectoryForCurrentUser
            update()
        }
    }
}

#if DESKKITTY_TESTS
    extension DeskConsole {
        /// Draw a new, offscreen console. Never run commands or copy the user's session.
        static func exampleImage(size: NSSize) -> CGImage {
            precondition(testing)
            let console = DeskConsole()
            console.place(R(origin: .zero, size: size))
            console.glass.isHidden = true
            console.title.stringValue = "~/Demo"
            console.append("❯ ", promptBlue)
            console.append("echo 'Hello, DeskKitty!'\nHello, DeskKitty!\n")
            let view = console.base
            view.layoutSubtreeIfNeeded()
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 3, pixelsHigh: Int(size.height) * 3,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = size
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep.cgImage!
        }

        var folder: URL { directory }
        func picture() -> Data {
            base.layoutSubtreeIfNeeded()
            let rep = base.bitmapImageRepForCachingDisplay(in: base.bounds)!
            base.cacheDisplay(in: base.bounds, to: rep)
            return rep.representation(using: .png, properties: [:])!
        }
        func run(_ command: String) {
            input.string = command
            execute()
        }

        func checkConsole() {
            guard testing else { return }
            func require(_ ok: Bool, _ line: Int = #line) {
                if !ok {
                    print("Console failure", line)
                    exit(49)
                }
            }
            func wait() {
                let end = Date().addingTimeInterval(4)
                while busy && Date() < end { CFRunLoopRunInMode(.defaultMode, 0.045, false) }
                require(!busy)
            }
            func render(_ file: String) {
                base.layoutSubtreeIfNeeded()
                base.displayIfNeeded()
                guard let rep = base.bitmapImageRepForCachingDisplay(in: base.bounds) else { return }
                base.cacheDisplay(in: base.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
            }
            let home = directory
            let old = panel.frame
            require(panel.isVisible && !expanded)
            render("console.png")
            focus()
            func key(_ flags: NSEvent.ModifierFlags) {
                let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                    windowNumber: panel.windowNumber, context: nil, characters: "\r",
                    charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
                input.keyDown(with: event)
            }
            input.setMarkedText(
                "한", selectedRange: NSRange(location: 1, length: 0),
                replacementRange: NSRange(location: 0, length: 0))
            require(input.hasMarkedText())
            execute()
            require(!busy && input.hasMarkedText())
            input.unmarkText()
            input.string = "pwd"
            let held = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, characters: "\r",
                charactersIgnoringModifiers: "\r", isARepeat: true, keyCode: 36)!
            input.keyDown(with: held)
            require(!busy && input.string == "pwd")
            input.string = ""
            print("PASS marked input and held Return do not run a command")
            input.insertText("pwd", replacementRange: NSRange(location: 0, length: 0))
            key(.shift)
            require(input.string == "pwd\n" && !busy)
            input.string = ""
            let draft = "printf '%s\\n' '" + String(repeating: "긴 명령어를 입력해도 ", count: 25) + "'"
            input.insertText(draft, replacementRange: NSRange(location: 0, length: 0))
            arrange()
            require(input.string == draft && !busy && input.frame.height > entry.frame.height)
            render("wrapped.png")
            let selection = NSRange(location: 14, length: 3)
            input.setSelectedRange(selection)
            key(.command)
            require(
                expanded && panel.frame.width > old.width && input.string == draft
                    && input.selectedRange() == selection)
            collapse()
            require(panel.frame == old && input.string == draft && input.selectedRange() == selection)
            input.string = "cd /private/tmp\nprintf '테스트 완료\\n'"
            execute()
            wait()
            require(log.string.contains("테스트 완료\n") && directory.path == "/private/tmp")
            input.string = "pwd"
            key([])
            wait()
            require(log.string.hasSuffix("/private/tmp\n"))
            render("results.png")
            let previous = log.string
            input.string = "pwd"
            resetPath.performClick(nil)
            require(
                directory.path == startDirectory.path
                    && title.stringValue == (startDirectory.path as NSString).abbreviatingWithTildeInPath)
            require(log.string == previous && input.string == "pwd" && !busy)
            render("reset.png")
            execute()
            wait()
            require(log.string.hasSuffix(startDirectory.path + "\n"))
            print("PASS path reset, command output and draft retained, verified with pwd")
            input.string = "exit 7"
            execute()
            wait()
            require(status.stringValue == "exit 7")
            input.string = "printf '%070000d' 0"
            execute()
            wait()
            require(log.string.contains("64 KB"))
            input.string = "sleep 8"
            execute()
            require(!resetPath.isEnabled)
            stop()
            wait()
            require(status.stringValue == "중지됨")
            clear()
            require(log.string.isEmpty)
            directory = home
            update()
            print(
                "PASS console wrapping, expansion, selection, restore, multiline, Korean UTF-8, cwd, exit, cancel, clear"
            )
        }
    }

#endif

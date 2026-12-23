import Cocoa
import UniformTypeIdentifiers

private final class FrostedBackground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 21.5, yRadius: 21.5)
        NSGradient(colors: [color(0x645d58, 0.40), color(0x312f30, 0.49), color(0x1b1b1e, 0.57)])!.draw(
            in: path, angle: 295)
        color(0xffffff, 0.24).setStroke()
        path.lineWidth = 0.85
        path.stroke()
    }
}

private final class ActionButton: NSButton {
    let danger: Bool
    private var over = false { didSet { needsDisplay = true } }
    init(_ label: String, _ frame: R, danger: Bool = false) {
        self.danger = danger
        super.init(frame: frame)
        title = label
        isBordered = false
        setButtonType(.momentaryChange)
        focusRingType = .exterior
        setAccessibilityLabel(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: bounds, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited],
                owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { over = true }
    override func mouseExited(with event: NSEvent) { over = false }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16).fill() }
    override func draw(_ rect: R) {
        let alpha: CGFloat = isHighlighted ? 0.32 : (over ? 0.21 : 0.125)
        let bg = danger ? color(0xffada3, isHighlighted ? 0.78 : (over ? 1 : 0.94)) : color(0xffffff, alpha)
        let textColor = danger ? color(0x531c19) : C.white
        pill(bounds.insetBy(dx: 0.5, dy: 0.5), 16, bg, color(0xffffff, 0.15), 0.65)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: textColor,
        ]
        let size = (title as NSString).size(withAttributes: attrs)
        let x = round(bounds.midX - size.width / 2) + (danger ? 10 : 0)
        if danger,
            let icon = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        {
            let box = R(
                x: x - 20, y: bounds.midY - icon.size.height / 2, width: icon.size.width,
                height: icon.size.height)
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            icon.draw(
                in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            ctx.setBlendMode(.sourceIn)
            ctx.setFillColor(textColor.cgColor)
            ctx.fill(box)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        (title as NSString).draw(at: P(x: x, y: round(bounds.midY - size.height / 2)), withAttributes: attrs)
    }
}

final class FolderConfirmation: NSPanel {
    override var canBecomeKey: Bool { true }
    private let cancel = ActionButton("취소", R(x: 16, y: 16, width: 115, height: 34))
    private let move = ActionButton("휴지통으로 이동", R(x: 139, y: 16, width: 155, height: 34), danger: true)
    private var accepted = false
    let header = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    let question = NSTextField(labelWithString: "폴더와 안에 있는 파일을 휴지통으로 옮길까요?")
    let material = NSVisualEffectView()
    init(_ entry: ShelfEntry, anchor: R, screen: NSScreen) {
        let bounds = R(x: 0, y: 0, width: 310, height: 152)
        super.init(contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        title = "휴지통으로 이동"
        level = .floating
        hasShadow = true
        appearance = NSAppearance(named: .darkAqua)
        backgroundColor = .clear
        let root = NSView(frame: bounds)
        contentView = root
        material.frame = bounds
        material.material = .hudWindow
        material.state = .active
        material.blendingMode = .behindWindow
        material.maskImage = NSImage(size: bounds.size, flipped: false) { r in
            pill(r, 22, .black)
            return true
        }
        root.addSubview(material)
        root.addSubview(FrostedBackground(frame: bounds))
        let folder = NSImageView(frame: R(x: 17, y: 93, width: 43, height: 43))
        folder.image = NSWorkspace.shared.icon(for: UTType.folder)
        folder.imageScaling = .scaleProportionallyUpOrDown
        folder.setAccessibilityElement(false)
        root.addSubview(folder)
        let path = entry.url.path
        let parent = entry.url.deletingLastPathComponent().standardizedFileURL.path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let shortPath =
            parent == desktop.path
            ? "데스크탑"
            : (parent == home
                ? "~" : (parent.hasPrefix(home + "/") ? "~" + String(parent.dropFirst(home.count)) : parent))
        func label(
            _ field: NSTextField, _ rect: R, _ size: CGFloat, _ weight: NSFont.Weight, _ opacity: CGFloat
        ) {
            field.frame = rect
            field.font = NSFont.systemFont(ofSize: size, weight: weight)
            field.textColor = color(0xffffff, opacity)
            field.maximumNumberOfLines = 1
            field.lineBreakMode = .byTruncatingMiddle
            field.cell?.usesSingleLineMode = true
            field.cell?.truncatesLastVisibleLine = true
            root.addSubview(field)
        }
        header.stringValue = entry.name.replacingOccurrences(of: "\n", with: " ")
        location.stringValue = shortPath
        label(header, R(x: 68, y: 114, width: 225, height: 22), 16, .semibold, 1)
        label(location, R(x: 68, y: 94, width: 225, height: 17), 12, .regular, 0.73)
        label(question, R(x: 17, y: 64, width: 276, height: 20), 13, .regular, 0.93)
        header.toolTip = path
        location.toolTip = path
        folder.toolTip = path
        header.setAccessibilityHelp(path)
        cancel.target = self
        cancel.action = #selector(dismissPanel)
        move.target = self
        move.action = #selector(acceptMove)
        root.addSubview(cancel)
        root.addSubview(move)
        cancel.nextKeyView = move
        move.nextKeyView = cancel
        initialFirstResponder = cancel
        let area = screen.visibleFrame.insetBy(dx: 12, dy: 12)
        let x = min(max(anchor.midX - bounds.width / 2, area.minX), area.maxX - bounds.width)
        let preferred = anchor.maxY + 12
        let y =
            preferred + bounds.height <= area.maxY
            ? preferred : max(area.minY, anchor.minY - bounds.height - 12)
        setFrameOrigin(P(x: round(x), y: round(y)))
    }

    @objc private func dismissPanel() { if NSApp.modalWindow === self { NSApp.stopModal(withCode: .cancel) } }
    @objc private func acceptMove() {
        guard NSApp.modalWindow === self else { return }
        accepted = true
        NSApp.stopModal(withCode: .OK)
    }

    override func cancelOperation(_ sender: Any?) { dismissPanel() }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && [53, 36, 76].contains(event.keyCode) {
            dismissPanel()
            return
        }
        super.sendEvent(event)
    }

    func ask() -> Bool {
        accepted = false
        defer { orderOut(nil) }
        return NSApp.runModal(for: self) == .OK && accepted
    }

    #if DESKKITTY_TESTS
        func checkControls() -> Bool {
            guard testing, question.intrinsicContentSize.width <= question.frame.width else { return false }
            func check(_ button: NSButton, _ expect: Bool) -> Bool {
                let timer = Timer(timeInterval: 0.12, repeats: false) { [weak self] _ in
                    guard let self, NSApp.modalWindow === self else { return }
                    button.performClick(nil)
                }
                RunLoop.main.add(timer, forMode: .modalPanel)
                let timeout = Timer(timeInterval: 2, repeats: false) { [weak self] _ in self?.dismissPanel() }
                RunLoop.main.add(timeout, forMode: .modalPanel)
                let value = ask()
                defer {
                    timer.invalidate()
                    timeout.invalidate()
                }
                return timeout.isValid && value == expect
            }
            return check(cancel, false) && check(move, true)
        }
    #endif

}

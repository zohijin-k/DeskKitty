import Cocoa

/// Keep the two navigation anchors stable when a selected third-party app disappears.
private func dockItems() -> [(String, URL)] {
    let system =
        ["/Applications/Safari.app"]
        + ["Notes", "Calendar", "Reminders"].map { "/System/Applications/" + $0 + ".app" }
    let paths = prefs.stringArray(forKey: "dockApps") ?? system
    let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
    var items = [("Finder", finder)]
    for path in paths.prefix(6) {
        let url = URL(fileURLWithPath: path)
        guard url.pathExtension == "app", FileManager.default.fileExists(atPath: path),
            !items.contains(where: { $0.1 == url })
        else { continue }
        items.append((url.deletingPathExtension().lastPathComponent, url))
    }
    items.append(
        ("다운로드", FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")))
    return items
}

final class QuickButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

final class SideDock: NSObject {
    let shortcuts = dockItems()
    var height: CGFloat { CGFloat(76 + 52 * (shortcuts.count - 1)) }
    lazy var panel = NSPanel(
        contentRect: R(x: 0, y: 0, width: 68, height: height), styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
    var start: TimeInterval?
    var until = 0.0
    var buttons = [QuickButton]()
    var screenFrame = R.zero
    var hover: Int?
    override init() {
        super.init()
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        let bg = NSVisualEffectView(frame: panel.contentView!.bounds)
        bg.material = .hudWindow
        bg.state = .active
        bg.blendingMode = .behindWindow
        bg.appearance = NSAppearance(named: .darkAqua)
        bg.wantsLayer = true
        bg.layer!.cornerRadius = 23
        bg.layer!.masksToBounds = true
        bg.layer!.borderColor = color(0xffffff, 0.25).cgColor
        bg.layer!.borderWidth = 0.85
        panel.contentView = bg
        for (i, entry) in shortcuts.enumerated() {
            let b = QuickButton(frame: frame(i, false))
            b.tag = i
            b.isBordered = false
            b.title = ""
            b.imagePosition = .imageOnly
            b.image = NSWorkspace.shared.icon(forFile: entry.1.path)
            b.imageScaling = .scaleProportionallyUpOrDown
            b.toolTip = entry.0
            b.setAccessibilityLabel(entry.0)
            b.target = self
            b.action = #selector(openItem(_:))
            bg.addSubview(b)
            buttons.append(b)
        }
        let sep = NSBox(frame: R(x: 11, y: 65, width: 46, height: 1))
        sep.boxType = .separator
        bg.addSubview(sep)
    }

    func frame(_ index: Int, _ active: Bool) -> R {
        let y = index == shortcuts.count - 1 ? 10 : Int(height) - 56 - index * 52
        let r = R(x: 11, y: y, width: 46, height: 46)
        return active ? r.insetBy(dx: -4, dy: -4) : r
    }

    @objc func openItem(_ sender: QuickButton) {
        hide()
        let i = sender.tag
        let url = i == 0 ? FileManager.default.homeDirectoryForCurrentUser : shortcuts[i].1
        if !NSWorkspace.shared.open(url) { NSSound.beep() }
    }

    func hide() {
        start = nil
        until = 0
        if panel.isVisible { panel.orderOut(nil) }
        highlight(nil)
    }

    func highlight(_ selected: Int?) {
        if selected == hover { return }
        hover = selected
        for (i, b) in buttons.enumerated() { b.frame = frame(i, selected == i) }
    }

    func track(_ pt: P, _ now: Double, _ screen: NSScreen) {
        let s = screen.frame
        let edge = pt.x >= s.minX && pt.x < s.minX + 3 && pt.y > s.minY + 28 && pt.y < s.maxY - 32
        if !panel.isVisible {
            guard edge else {
                start = nil
                return
            }
            if start == nil { start = now }
            guard now - start! >= 0.14 else { return }
            let safe = screen.visibleFrame
            let origin = P(
                x: s.minX + 7,
                y: round(
                    min(safe.maxY - panel.frame.height - 8, max(safe.minY + 8, pt.y - panel.frame.height / 2))
                ))
            screenFrame = s
            panel.setFrameOrigin(origin)
            panel.orderFrontRegardless()
            until = now + 0.65
        }
        let area = panel.frame.insetBy(dx: -13, dy: -12)
        if area.contains(pt) {
            until = now + 0.32
            let p = panel.convertPoint(fromScreen: pt)
            highlight(buttons.first(where: { $0.frame.contains(p) })?.tag)
        } else if now > until {
            hide()
        }
    }

    func poll() {
        let pt = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pt) }) else {
            hide()
            return
        }
        if panel.isVisible && screen.frame != screenFrame { hide() }
        track(pt, ProcessInfo.processInfo.systemUptime, screen)
    }
}

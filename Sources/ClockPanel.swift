import Cocoa

var cornerGrid: Bool { prefs.bool(forKey: "cornerGrid") }
/// Weather, calendar and reminders, in card order. Their shared space stays reserved while any of
/// them is visible, so hiding one card never moves the others.
let cardKeys = ["weatherOn", "calendarOn", "remindersOn"]
/// Up to 1.4.0 one switch controlled all three cards. Its last value becomes their default.
func cardDefaults(_ grouped: Any?) -> [String: Any] {
    Dictionary(uniqueKeysWithValues: cardKeys.map { ($0, (grouped as? Bool) ?? true) })
}
var cardsOn: Bool { cardKeys.contains { prefs.bool(forKey: $0) } }
var gridRowHeight: CGFloat {
    cornerGrid && cardsOn ? 24 + max(CardLayout.size(0).height, CardLayout.size(1).height) : 0
}
var gridRight: CGFloat {
    cornerGrid && cardsOn ? 24 + max(CardLayout.size(0).width, CardLayout.size(2).width) : 0
}
var stripEnabled: Bool { prefs.bool(forKey: "shelf") && prefs.bool(forKey: "shelfBelow") }
var clockBottom: CGFloat {
    let gap: CGFloat = prefs.bool(forKey: "shelfAtDock") ? stripHeight + 45 : stripHeight + 21
    return gridRowHeight + (stripEnabled ? gap : 0)
}
var clockTop: CGFloat { cornerGrid ? 4 : (cardsOn ? reminderPanelHeight + 9 : 0) }
final class ClockPanel: NSPanel {
    let key: String
    init(_ view: NSView, _ name: String) {
        key = name
        super.init(
            contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        contentView = view
        title = name
    }
    var positionKey: String { cornerGrid ? "cornerClockPosition" : key + "Position" }
    func position(_ suggested: P) {
        if let stored = prefs.string(forKey: positionKey) {
            let p = NSPointFromString(stored)
            let r = R(origin: p, size: frame.size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.contains(r) }) {
                setFrameOrigin(p)
                return
            }
        }
        setFrameOrigin(suggested)
    }

    func keepInView() {
        let box = (screen ?? NSScreen.screens[0]).visibleFrame
        let grid = cornerGrid && cardsOn
        let requiredWidth = grid ? max(frame.width, CardLayout.size(1).width) : frame.width
        let extra = grid ? max(0, CardLayout.size(2).height - frame.height) : 0
        let x = min(max(frame.minX, box.minX + (cornerGrid ? 8 : 0)), box.maxX - requiredWidth - gridRight)
        let y = min(max(frame.minY, box.minY + clockBottom + extra), box.maxY - frame.height - clockTop)
        setFrameOrigin(P(x: x, y: y))
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown && !ignoresMouseEvents {
            performDrag(with: event)
            keepInView()
            prefs.set(NSStringFromPoint(frame.origin), forKey: positionKey)
        } else {
            super.sendEvent(event)
        }
    }

    func setup(_ edit: Bool) {
        ignoresMouseEvents = !edit
        level = edit ? .floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        if prefs.bool(forKey: key) { orderFrontRegardless() } else { orderOut(nil) }
    }
}

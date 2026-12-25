import Cocoa

/// A desktop panel with the shared glass background. The card draws inside an
/// 8 × 4 point margin that is left for the window shadow.
class GlassWidget<Card: NSView> {
    let view: Card
    let panel: NSPanel
    private let glass = NSVisualEffectView()

    init(_ view: Card, title: String, on custom: NSPanel? = nil) {
        self.view = view
        panel =
            custom
            ?? NSPanel(
                contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                defer: false)
        panel.title = title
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
        panel.invalidateCursorRects(for: view)
    }

    func show(_ visible: Bool) {
        if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }
}

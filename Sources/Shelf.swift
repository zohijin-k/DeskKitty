import Cocoa

final class ShelfFace: NSView {
    weak var owner: FolderShelf?
    var acceptingDrop = false { didSet { needsDisplay = true } }
    var hovered: Int? { didSet { if oldValue != hovered { needsDisplay = true } } }
    var horizontal: Bool { owner?.horizontal == true }
    override func draw(_ dirtyRect: R) {
        if horizontal { stripPanel(bounds.width, hovered) } else { shelfPanel(hovered) }
        if let i = hovered, entries.indices.contains(i), !acceptingDrop {
            let r = removeTarget(i).insetBy(dx: 2, dy: 2)
            pill(r, 9, color(0x353539, 0.92), color(0xffffff, 0.55), 0.7)
            pill(R(x: r.midX - 4.5, y: r.midY - 0.85, width: 9, height: 1.7), 0.85, .white)
        }
        if acceptingDrop { pill(bounds.insetBy(dx: 2, dy: 2), 21, color(0x72cfff, 0.18), color(0xa3deff), 2) }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    var handle: R { horizontal ? .zero : R(x: 10, y: shelfHeight - 50, width: 181, height: 48) }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
        if !horizontal { addCursorRect(handle, cursor: .openHand) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas { removeTrackingArea(a) }
        addTrackingArea(
            NSTrackingArea(
                rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
                owner: self, userInfo: nil))
    }

    func row(_ event: NSEvent) -> Int? {
        rowAt(convert(event.locationInWindow, from: nil))
    }

    func cell(_ index: Int) -> R {
        horizontal
            ? folderCell(index, bounds.width)
            : R(x: 0, y: shelfHeight - 100 - Double(index * 53), width: bounds.width, height: 53)
    }

    func removeTarget(_ i: Int) -> R {
        let r = cell(i)
        return horizontal
            ? R(x: r.maxX - 27, y: r.maxY - 27, width: 22, height: 22)
            : R(x: r.maxX - 39, y: r.midY - 11, width: 22, height: 22)
    }

    func rowAt(_ point: P) -> Int? {
        guard bounds.contains(point) else { return nil }
        return entries.indices.first { cell($0).contains(point) }
    }

    override func mouseMoved(with event: NSEvent) { hovered = row(event) }
    override func mouseEntered(with event: NSEvent) { hovered = row(event) }
    override func mouseExited(with event: NSEvent) { hovered = nil }
    private var pressedMinus: URL?
    func removalMenu(for entry: ShelfEntry) -> NSMenu {
        let menu = NSMenu(title: entry.name)
        menu.autoenablesItems = false
        owner?.addRemovalOptions(entry, to: menu)
        return menu
    }

    override func mouseUp(with event: NSEvent) {
        defer { pressedMinus = nil }
        guard let url = pressedMinus, let i = row(event), entries[i].url == url else { return }
        let target = removeTarget(i)
        guard target.contains(convert(event.locationInWindow, from: nil)) else { return }
        let menu = removalMenu(for: entries[i])
        menu.popUp(positioning: nil, at: P(x: target.maxX + 4, y: target.maxY), in: self)
        hovered = nil
    }

    override func mouseDown(with event: NSEvent) {
        pressedMinus = nil
        if event.modifierFlags.contains(.control) {
            popup(event)
            return
        }
        if entries.isEmpty {
            owner?.chooseFolders()
            return
        }
        if handle.contains(convert(event.locationInWindow, from: nil)), let window {
            hovered = nil
            window.performDrag(with: event)
            owner?.saveDrag()
            return
        }
        if let i = row(event), i == hovered,
            removeTarget(i).contains(convert(event.locationInWindow, from: nil))
        {
            if event.clickCount == 1 { pressedMinus = entries[i].url }
            return
        }
        if row(event) == nil {
            popup(event)
            return
        }
        if let i = row(event), !NSWorkspace.shared.open(entries[i].url) { NSSound.beep() }
    }

    override func rightMouseDown(with event: NSEvent) { popup(event) }
    func popup(_ event: NSEvent) {
        let menu = contextMenu(for: row(event))
        NSMenu.popUpContextMenu(menu, with: event, for: self)
        hovered = nil
    }

    func contextMenu(for selected: Int?) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(Choice("폴더 추가…", false) { [weak self] in self?.owner?.chooseFolders() })
        if let list = owner?.listMenu() { menu.addItem(list) }
        menu.addItem(.separator())
        if let i = selected {
            let entry = entries[i]
            menu.addItem(Choice("Finder에서 열기", false) { NSWorkspace.shared.open(entry.url) })
            if let code = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.VSCode") {
                menu.addItem(
                    Choice("VS Code에서 열기", false) {
                        NSWorkspace.shared.open([entry.url], withApplicationAt: code, configuration: .init())
                    })
            }
            menu.addItem(
                Choice("경로 복사", false) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(entry.url.path, forType: .string)
                })
            menu.addItem(.separator())
            owner?.addRemovalOptions(entry, to: menu)
            menu.addItem(.separator())
        }
        if let index = selected,
            let children = try? FileManager.default.contentsOfDirectory(
                at: entries[index].url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ).filter(directory).sorted(by: {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }), !children.isEmpty
        {
            let projects = NSMenu()
            for url in children {
                projects.addItem(Choice(url.lastPathComponent, false) { NSWorkspace.shared.open(url) })
            }
            let item = NSMenuItem(title: "하위 폴더", action: nil, keyEquivalent: "")
            item.submenu = projects
            menu.addItem(item)
        }
        menu.addItem(
            Choice("왼쪽 아래에 가로로 놓기", owner?.bottomLeft == true) { [weak self] in
                self?.owner?.dockPosition(left: true)
            })
        menu.addItem(
            Choice("Dock 위 중앙에 놓기", owner?.aboveDock == true && owner?.bottomLeft == false) { [weak self] in
                self?.owner?.dockPosition()
            })
        menu.addItem(
            Choice("시계 아래 가로로 놓기", owner?.belowClock == true) { [weak self] in self?.owner?.followClock() })
        menu.addItem(Choice("왼쪽 위에 세로로 놓기", false) { [weak self] in self?.owner?.snap(left: true) })
        menu.addItem(Choice("오른쪽 한 칸 비우고 세로로 놓기", false) { [weak self] in self?.owner?.snap(left: false) })
        menu.addItem(.separator())
        menu.addItem(
            Choice("바탕화면 원본 아이콘 숨기기", prefs.bool(forKey: "hideOriginals")) { [weak self] in
                prefs.set(!prefs.bool(forKey: "hideOriginals"), forKey: "hideOriginals")
                self?.owner?.changed?()
            })
        menu.addItem(
            Choice("보관함 끄고 폴더 복원", false) { [weak self] in
                prefs.set(false, forKey: "shelf")
                self?.owner?.changed?()
            })
        return menu
    }
}

final class FolderShelf {
    weak var clock: NSWindow?
    var horizontal: Bool { prefs.bool(forKey: "shelfBelow") }
    var aboveDock: Bool { horizontal && prefs.bool(forKey: "shelfAtDock") }
    var bottomLeft: Bool { aboveDock && prefs.bool(forKey: "shelfBottomLeft") }
    var belowClock: Bool { horizontal && !aboveDock }
    var changed: (() -> Void)?
    var clearCustom: (() -> Void)?
    let panel = NSPanel(
        contentRect: R(x: 0, y: 0, width: 240, height: shelfHeight),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let face = ShelfFace(frame: R(x: 0, y: 0, width: 240, height: shelfHeight))
    let fm = FileManager.default
    var nextScan = Date.distantPast
    func rescan() {
        guard !testing, Date() >= nextScan, prefs.bool(forKey: "shelf") else { return }
        nextScan = Date().addingTimeInterval(8)
        let updated = currentFolders()
        if updated.map({ $0.url }) != entries.map({ $0.url }) {
            entries = updated
            setMode()
            changed?()
            face.hovered = nil
            face.needsDisplay = true
            addTips()
        }
    }

    func fit(_ size: NSSize, logical: NSSize? = nil) {
        let design = logical ?? size
        guard size != face.frame.size || design != face.bounds.size else { return }
        panel.setContentSize(size)
        face.frame = panel.contentView!.bounds
        face.bounds = R(origin: .zero, size: design)
        if let base = panel.contentView?.subviews.first as? NSVisualEffectView {
            base.frame = face.frame
            let radius: CGFloat = (horizontal ? 22 : 23) * size.height / design.height
            base.maskImage = NSImage(size: size, flipped: false) { r in
                pill(r, radius, .black)
                return true
            }
        }
        face.hovered = nil
        face.needsDisplay = true
        addTips()
        panel.invalidateCursorRects(for: face)
    }
    var tipOwners = [NSString]()
    func addTips() {
        face.removeAllToolTips()
        tipOwners = entries.map { $0.url.path as NSString }
        for i in entries.indices {
            face.addToolTip(face.cell(i), owner: tipOwners[i], userData: nil)
        }
    }
    private lazy var icons: IconJournal = {
        if testing { return IconJournal(file: nil) }
        let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support")
        let file = support.appendingPathComponent(Bundle.main.bundleIdentifier! + "/icons.json")
        let legacy = prefs.dictionary(forKey: "deskKittyHiddenInodes") as? [String: String] ?? [:]
        return IconJournal(file: file, legacy: legacy)
    }()
    var saved: [String: String] { icons.saved }
    var access: [String: Int32] { icons.handles }
    var recoveryPending: Bool { icons.failed || !icons.saved.isEmpty }

    init() {
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.title = "내 폴더"
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        let base = NSVisualEffectView(frame: face.bounds)
        base.material = .hudWindow
        base.appearance = NSAppearance(named: .darkAqua)
        base.state = .active
        base.blendingMode = .behindWindow
        base.maskImage = NSImage(size: face.bounds.size, flipped: false) { r in
            pill(r, 23, .black)
            return true
        }
        base.alphaValue = 0.75
        panel.contentView!.addSubview(base)
        panel.contentView!.addSubview(face)
        face.owner = self
        face.registerForDraggedTypes([.fileURL])
        face.setAccessibilityLabel("내 폴더")
        addTips()
    }
    func conceal(_ urls: [URL]) { icons.conceal(urls) }
    func restore(_ urls: [URL]) { icons.restore(urls) }
    func syncIcons(_ targets: [URL], root: URL = desktop) {
        icons.sync(targets, root: root)
        if !testing && !icons.failed {
            // Keep the previous release's recovery key usable after a downgrade.
            prefs.set(icons.saved, forKey: "deskKittyHiddenInodes")
        }
    }

    func setMode() {
        let on = prefs.bool(forKey: "shelf")
        if !testing {
            syncIcons(on && prefs.bool(forKey: "hideOriginals") ? entries.map { $0.url } : [])
        }
        place()
        if on { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }
    // Keep the Finder column free whether or not it currently contains files.
    static let reserved: CGFloat = 180
    func limits(_ frame: R) -> R {
        let left = frame.minX + (bottomLeft ? 32 : 88)
        let right = max(left, frame.maxX - Self.reserved - panel.frame.width)
        let bottom = frame.minY + 8
        let top = max(bottom, frame.maxY - 8 - panel.frame.height)
        return R(x: left, y: bottom, width: right - left, height: top - bottom)
    }

    func clamped(_ point: P, _ f: R) -> P {
        let r = limits(f)
        return P(x: round(min(max(r.minX, point.x), r.maxX)), y: round(min(max(r.minY, point.y), r.maxY)))
    }

    func dockPosition(left: Bool = false) {
        clearCustom?()
        prefs.set(left, forKey: "shelfBottomLeft")
        prefs.set(true, forKey: "shelfBelow")
        prefs.set(true, forKey: "shelfAtDock")
        changed?()
    }

    func followClock() {
        clearCustom?()
        prefs.set(false, forKey: "shelfAtDock")
        prefs.set(true, forKey: "shelfBelow")
        changed?()
    }

    func snap(left: Bool) {
        clearCustom?()
        prefs.set(false, forKey: "shelfBelow")
        prefs.removeObject(forKey: "shelfOrigin")
        prefs.set(left, forKey: "shelfOnLeft")
        changed?()
    }

    func saveDrag() {
        clearCustom?()
        guard let f = NSScreen.screens.first?.visibleFrame else { return }
        let point = clamped(panel.frame.origin, f)
        panel.setFrameOrigin(point)
        prefs.set(NSStringFromPoint(point), forKey: "shelfOrigin")
    }

    func place() {
        if aboveDock, let f = NSScreen.screens.first?.visibleFrame {
            let width = CGFloat(16 + max(2, entries.count) * 118)
            fit(NSSize(width: width, height: stripHeight))
            let x = bottomLeft ? f.minX + 32 : f.midX - width / 2
            panel.setFrameOrigin(clamped(P(x: x, y: f.minY + 29), f))
            return
        }
        if belowClock, let clock, let f = (clock.screen ?? NSScreen.screens.first)?.visibleFrame {
            let preferred = max(clock.frame.width, CGFloat(entries.count) * 118 + 16)
            let width = min(preferred, max(240, f.width - Self.reserved - 88))
            fit(NSSize(width: width, height: stripHeight))
            let visibleBottom =
                cornerGrid && cardsOn
                ? CardLayout.rects(clock.frame).map { $0.minY }.min()! - 4 : clock.frame.minY
            let point = P(x: clock.frame.midX - width / 2, y: visibleBottom - 13 - stripHeight)
            panel.setFrameOrigin(clamped(point, f))
            return
        }
        fit(NSSize(width: 240, height: shelfHeight))
        guard let f = NSScreen.screens.first?.visibleFrame else { return }
        let r = limits(f)
        let side = prefs.bool(forKey: "shelfOnLeft") ? r.minX : r.maxX
        let point =
            prefs.string(forKey: "shelfOrigin").map(NSPointFromString)
            ?? P(x: side, y: f.maxY - 18 - shelfHeight)
        panel.setFrameOrigin(clamped(point, f))
    }
}

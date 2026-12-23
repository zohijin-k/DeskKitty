import Cocoa

/// Raw values are persisted. Append new widgets without renumbering existing cases.
enum Piece: Int, CaseIterable, Codable {
    case clock, weather, calendar, reminders, shelf, garden, monitor, terminal
    var label: String { ["시계", "날씨", "달력", "미리 알림", "폴더", "GitHub 잔디", "시스템 모니터", "터미널"][rawValue] }
    var isCard: Bool { self != .clock && self != .shelf && self != .terminal }
    var minimum: NSSize {
        switch self {
        case .terminal: return NSSize(width: 285, height: 148)
        case .clock: return NSSize(width: 154, height: 80)
        case .weather: return NSSize(width: 122, height: 62)
        case .calendar: return NSSize(width: 146, height: 60)
        case .reminders: return NSSize(width: 146, height: 121)
        case .garden: return NSSize(width: 218, height: 98)
        case .monitor: return NSSize(width: 146, height: 98)
        case .shelf: return NSSize(width: 155, height: 66)
        }
    }
}
typealias Geometry = [Piece: R]
private let editorKey = "customWidgetFrames.v1"
private final class EditBar: NSPanel {
    override var canBecomeKey: Bool { true }
    weak var editor: LayoutEditor?
    override func sendEvent(_ e: NSEvent) {
        if e.type == .keyDown {
            if e.keyCode == 53 {
                editor?.cancel()
                return
            }
            if e.keyCode == 36 || e.keyCode == 76 {
                editor?.save()
                return
            }
        }
        super.sendEvent(e)
    }
}

private final class HandleView: NSView {
    weak var editor: LayoutEditor?
    var key: Piece = .clock
    var origin = P.zero
    var original = R.zero
    var corner: Int?
    var tracking = false
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    var dots: [P] {
        let r = bounds.insetBy(dx: 7, dy: 7)
        return [
            P(x: r.minX, y: r.minY), P(x: r.maxX, y: r.minY), P(x: r.minX, y: r.maxY),
            P(x: r.maxX, y: r.maxY),
        ]
    }

    func grip(_ p: P) -> Int? { dots.firstIndex { abs($0.x - p.x) <= 12 && abs($0.y - p.y) <= 12 } }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
        for dot in dots {
            addCursorRect(R(x: dot.x - 12, y: dot.y - 12, width: 24, height: 24), cursor: .crosshair)
        }
    }

    override func draw(_ rect: R) {
        let r = bounds.insetBy(dx: 7, dy: 7)
        let tint = tracking ? color(0x9deaff) : C.white
        pill(bounds, 0, color(0xffffff, 0.004))
        pill(r, 14, color(0xffffff, tracking ? 0.055 : 0.01), color(0x242331, 0.3), 2.6)
        pill(r, 14, .clear, tint.withAlphaComponent(0.9), 1.2)
        for p in dots {
            pill(R(x: p.x - 5, y: p.y - 5, width: 10, height: 10), 5, tint, color(0x131620, 0.62), 0.8)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let editor else { return }
        original = editor.frame(key)
        origin = NSEvent.mouseLocation
        corner = grip(convert(event.locationInWindow, from: nil))
        tracking = true
        needsDisplay = true
        editor.bringForward(key)
        editor.describe(key)
    }

    override func mouseDragged(with event: NSEvent) {
        guard tracking, let editor else { return }
        let p = NSEvent.mouseLocation
        editor.drag(
            key, original, corner, P(x: p.x - origin.x, y: p.y - origin.y),
            event.modifierFlags.contains(.shift))
    }

    override func mouseUp(with event: NSEvent) {
        tracking = false
        needsDisplay = true
        editor?.hint()
        if let window { window.invalidateCursorRects(for: self) }
    }
}

final class LayoutEditor: NSObject {
    unowned let app: DeskApp
    private var covers = [Piece: NSPanel]()
    private var bar: EditBar?
    private let info = NSTextField(labelWithString: "")
    private(set) var active = false
    private(set) var saved = Geometry()
    private var staged = Geometry()
    private var dirty = false
    private var savedLevel: [Piece: NSWindow.Level] = [:]
    private var ignore = [Piece: Bool]()
    private let layer = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
    var custom: Bool { !saved.isEmpty }
    init(_ app: DeskApp) {
        self.app = app
        if !testing, let data = prefs.data(forKey: editorKey),
            let layout = try? JSONDecoder().decode(Geometry.self, from: data)
        {
            saved = layout.filter {
                [$0.value.minX, $0.value.minY, $0.value.width, $0.value.height].allSatisfy { $0.isFinite }
                    && $0.value.width > 0 && $0.value.height > 0
            }
        }
        super.init()
    }

    func persist() {
        if !testing { prefs.set(try? JSONEncoder().encode(saved), forKey: editorKey) }
    }

    func window(_ key: Piece) -> NSWindow {
        switch key {
        case .terminal: return app.console.panel
        case .clock: return app.timeWidget
        case .shelf: return app.shelf.panel
        case .garden, .monitor: return app.insights.row.windows[key.rawValue - 5]
        default: return app.compact.windows[key.rawValue - 1]
        }
    }

    func frame(_ key: Piece) -> R {
        if key == .terminal { return app.console.compactFrame }
        let box = window(key).frame
        return key.isCard ? box.insetBy(dx: 8, dy: 4) : box
    }
    var area: R { NSScreen.screens[0].visibleFrame }
    func areaFor(_ p: P) -> R {
        (NSScreen.screens.first { $0.frame.contains(p) }?.visibleFrame ?? area)
    }
    var shelfBase: NSSize {
        app.shelf.horizontal
            ? NSSize(width: CGFloat(16 + max(2, entries.count) * 118), height: stripHeight)
            : NSSize(width: 240, height: shelfHeight)
    }

    func bounded(_ key: Piece, _ proposed: R, within area: R) -> R {
        let border: CGFloat = key.isCard ? 8 : 1
        let f = area.insetBy(dx: border, dy: border)
        var w = min(f.width, max(key.minimum.width, proposed.width))
        var h = min(f.height, max(key.minimum.height, proposed.height))
        if key == .clock {
            h = round(w * 216 / 418)
            if h > f.height {
                h = f.height
                w = floor(h * 418 / 216)
            }
        }
        if key == .shelf {
            let s = shelfBase
            let requested = app.shelf.horizontal ? proposed.height / s.height : proposed.width / s.width
            let k = min(max(0.7, requested), f.width / s.width, f.height / s.height)
            w = round(s.width * k)
            h = round(s.height * k)
        }
        let x = max(f.minX, min(proposed.minX, f.maxX - w))
        let y = max(f.minY, min(proposed.maxY - h, f.maxY - h))
        return R(x: round(x), y: round(y), width: round(w), height: round(h))
    }

    /// Saved rectangles describe visible content. Convert to padded AppKit windows
    /// only here so repeated edit and restore cycles do not grow the card margins.
    func put(_ key: Piece, _ r: R) {
        let panel = window(key)
        let box = key.isCard ? r.insetBy(dx: -8, dy: -4) : r
        switch key {
        case .terminal: app.console.place(box)
        case .clock:
            if box.size != panel.frame.size {
                panel.setContentSize(box.size)
                let scale = min(Double(box.width) / 418, Double(box.height) / 216)
                app.clock.style(scale, prefs.double(forKey: "glass") / 100)
            }
        case .garden, .monitor: app.insights.row.resize(key.rawValue - 5, box.size)
        case .shelf: app.shelf.fit(box.size, logical: shelfBase)
        default: app.compact.resize(key.rawValue - 1, box.size)
        }
        if key != .terminal { panel.setFrameOrigin(box.origin) }
        covers[key]?.setFrame(r.insetBy(dx: -7, dy: -7), display: true)
        covers[key]?.contentView?.needsDisplay = true
    }

    func placeInsights(_ layout: Geometry) {
        let keys: [Piece] = [.garden, .monitor]
        let cal = frame(.calendar)
        let sky = frame(.weather)
        let region = areaFor(P(x: cal.midX, y: cal.midY)).insetBy(dx: 8, dy: 8)
        var occupied = Piece.allCases.filter {
            window($0).isVisible && ((!keys.contains($0) && $0 != .terminal) || layout[$0] != nil)
        }.map(frame)
        for key in keys where layout[key] == nil {
            let base = key == .garden ? cal : sky
            let width = key == .garden ? min(360, max(250, base.width)) : min(240, max(170, base.width))
            let top = min(cal.minY, sky.minY) - 16
            let start = R(x: base.minX, y: top - 138, width: width, height: 138)
            func fits(_ r: R) -> Bool {
                region.contains(r) && !occupied.contains { $0.insetBy(dx: -8, dy: -8).intersects(r) }
            }
            var target = start
            if !fits(start) {
                let xs = [region.minX + 24, base.minX] + occupied.map { $0.maxX + 16 }
                let ys = [top, region.maxY - 16] + occupied.map { $0.minY - 16 }
                let possible = ys.flatMap { y in
                    xs.map { x in R(x: x, y: y - 138, width: width, height: 138) }
                }
                func distance(_ r: R) -> CGFloat { abs(r.minX - start.minX) + abs(r.maxY - top) }
                target =
                    possible.filter(fits).min { distance($0) < distance($1) }
                    ?? bounded(key, start, within: region)
            }
            put(key, target)
            if window(key).isVisible { occupied.append(target) }
        }
        if layout[.terminal] == nil {
            let x = cal.minX
            let top = min(sky.minY, cal.minY) - 16
            let xs = [x, region.minX + 24] + occupied.map { $0.maxX + 16 }
            let ys = [top, region.maxY - 16] + occupied.map { $0.minY - 16 }
            func distance(_ r: R) -> CGFloat { abs(r.minX - x) * 2 + abs(r.maxY - top) }
            for (w, h) in [(380.0, 178.0), (320.0, 154.0), (285.0, 148.0)] {
                let choices = ys.flatMap { y in xs.map { x in R(x: x, y: y - h, width: w, height: h) } }
                let free = choices.filter { r in
                    region.contains(r) && !occupied.contains { $0.insetBy(dx: -8, dy: -8).intersects(r) }
                }
                if let target = free.min(by: { distance($0) < distance($1) }) {
                    put(.terminal, target)
                    return
                }
            }
            put(.terminal, bounded(.terminal, R(x: x, y: top - 148, width: 285, height: 148), within: region))
        }
    }

    func restore() {
        let layout = active ? staged : saved
        for (key, r) in layout {
            let f = areaFor(P(x: r.midX, y: r.midY))
            put(key, bounded(key, r, within: f))
        }
        placeInsights(layout)
    }

    func resetPlacement(_ key: Piece) {
        if saved.removeValue(forKey: key) != nil { persist() }
    }

    func preset(_ key: Piece, size: NSSize) {
        guard var r = saved[key] else { return }
        r.origin.y = r.maxY - size.height
        r.size = size
        saved[key] = bounded(key, r, within: areaFor(P(x: r.midX, y: r.midY)))
        persist()
    }

    func resetAll() {
        saved.removeAll()
        persist()
        app.apply()
    }

    func drag(_ key: Piece, _ start: R, _ corner: Int?, _ delta: P, _ proportional: Bool = false) {
        guard active else { return }
        var r = start
        if let corner {
            let left = corner % 2 == 0
            let lower = corner < 2
            let dx = left ? -delta.x : delta.x
            let dy = lower ? -delta.y : delta.y
            var w = max(key.minimum.width, start.width + dx)
            var h = max(key.minimum.height, start.height + dy)
            if key == .clock || key == .shelf || proportional {
                let relative =
                    (start.width * dx + start.height * dy)
                    / (start.width * start.width + start.height * start.height)
                let scale = max(
                    1 + relative, key.minimum.width / start.width, key.minimum.height / start.height)
                w = start.width * scale
                h = start.height * scale
            }
            r = R(
                x: left ? start.maxX - w : start.minX, y: lower ? start.maxY - h : start.minY, width: w,
                height: h)
            let region = areaFor(P(x: start.midX, y: start.midY))
            r = bounded(key, r, within: region)
            if left { r.origin.x = start.maxX - r.width }
            if lower { r.origin.y = start.maxY - r.height }
            r = bounded(key, r, within: region)
        } else {
            r = r.offsetBy(dx: delta.x, dy: delta.y)
            r = bounded(key, r, within: areaFor(P(x: r.midX, y: r.midY)))
        }
        staged[key] = r
        dirty = true
        put(key, r)
        describe(key)
    }

    /// Capture a working copy. Dragging changes the preview, while only Save commits it.
    func begin() {
        guard !active else { return }
        app.console.collapse()
        app.dock.hide()
        active = true
        dirty = false
        staged = saved
        for key in Piece.allCases where window(key).isVisible {
            let panel = window(key)
            staged[key] = frame(key)
            savedLevel[key] = panel.level
            ignore[key] = panel.ignoresMouseEvents
            panel.ignoresMouseEvents = true
            panel.level = .floating
            panel.orderFrontRegardless()
            let rect = frame(key).insetBy(dx: -7, dy: -7)
            let cover = NSPanel(
                contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                defer: false)
            cover.title = key.label + " 편집"
            cover.isReleasedWhenClosed = false
            cover.hidesOnDeactivate = false
            cover.isOpaque = false
            cover.backgroundColor = .clear
            cover.level = layer
            cover.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
            let handle = HandleView(frame: R(origin: .zero, size: rect.size))
            handle.key = key
            handle.editor = self
            handle.toolTip = "드래그해서 이동 · 모서리를 끌어서 크기 조절"
            handle.setAccessibilityLabel(cover.title)
            cover.contentView = handle
            cover.orderFrontRegardless()
            covers[key] = cover
        }
        showBar()
        app.rebuild()
    }

    func bringForward(_ key: Piece) {
        window(key).orderFrontRegardless()
        covers[key]?.orderFrontRegardless()
    }

    func describe(_ key: Piece) {
        let r = frame(key)
        info.stringValue = "\(key.label)    \(Int(r.width)) × \(Int(r.height)) pt"
    }

    func hint() { info.stringValue = "끌어서 이동   ·   모서리로 크기 조절" }
    private func showBar() {
        let rect = R(x: round(area.midX - 222), y: area.minY + 16, width: 444, height: 52)
        let p = EditBar(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        p.editor = self
        p.isReleasedWhenClosed = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.title = "위젯 자유 편집"
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        p.hasShadow = true
        p.level = NSWindow.Level(rawValue: layer.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        let base = NSVisualEffectView(frame: R(origin: .zero, size: rect.size))
        base.material = .hudWindow
        base.appearance = NSAppearance(named: .darkAqua)
        base.state = .active
        base.maskImage = NSImage(size: rect.size, flipped: false) { r in
            pill(r, 22, .black)
            return true
        }
        p.contentView = base
        info.frame = R(x: 17, y: 16, width: 215, height: 19)
        info.textColor = .white
        info.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        hint()
        base.addSubview(info)
        for (title, x, w, action) in [
            ("초기화", 231, 68, #selector(resetPreview)), ("취소", 301, 60, #selector(cancel)),
            ("완료", 363, 68, #selector(save)),
        ] {
            let button = NSButton(title: title, target: self, action: action)
            button.frame = R(x: x, y: 10, width: w, height: 32)
            if title == "완료" { button.keyEquivalent = "\r" }
            base.addSubview(button)
        }
        bar = p
        if !testing { NSApp.activate(ignoringOtherApps: true) }
        p.makeKeyAndOrderFront(nil)
    }

    @objc func resetPreview() {
        guard active else { return }
        staged.removeAll()
        app.arrange()
        app.shelf.place()
        placeInsights([:])
        for (key, cover) in covers {
            cover.setFrame(frame(key).insetBy(dx: -7, dy: -7), display: true)
        }
        dirty = true
        hint()
    }

    @objc func save() { end(true) }
    @objc func cancel() { end(false) }
    private func end(_ commit: Bool) {
        guard active else { return }
        active = false
        if commit && dirty {
            saved = staged
            persist()
        }
        bar?.orderOut(nil)
        bar = nil
        for (key, cover) in covers {
            cover.orderOut(nil)
            let panel = window(key)
            panel.level = savedLevel[key] ?? .normal
            panel.ignoresMouseEvents = ignore[key] ?? false
        }
        covers.removeAll()
        savedLevel.removeAll()
        ignore.removeAll()
        staged.removeAll()
        app.apply()
    }
}

#if DESKKITTY_TESTS
    extension LayoutEditor {
        func runChecks() {
            guard testing else { return }
            func require(_ flag: Bool, _ line: Int = #line) {
                if !flag {
                    print("Editor test failure", line)
                    exit(44)
                }
            }
            func boxes() -> Geometry {
                Dictionary(uniqueKeysWithValues: Piece.allCases.map { ($0, frame($0)) })
            }
            let initial = boxes()
            begin()
            require(active && covers.count == Piece.allCases.count && bar?.isVisible == true)
            for key in Piece.allCases {
                guard let handle = covers[key]?.contentView as? HandleView else { exit(46) }
                require(
                    handle.grip(handle.dots[1]) == 1
                        && handle.grip(P(x: handle.bounds.midX, y: handle.bounds.midY)) == nil)
                let before = boxes()
                let old = frame(key)
                drag(key, old, nil, P(x: 27, y: -12))
                require(frame(key).minX == old.minX + 27)
                drag(key, frame(key), 1, P(x: 45, y: -21))
                require(frame(key).width > old.width && frame(key).height > old.height)
                for other in Piece.allCases where other != key { require(before[other] == frame(other)) }
                let resized = frame(key)
                drag(key, resized, nil, P(x: -4000, y: 3500))
                require(area.contains(window(key).frame))
                drag(key, resized, nil, P(x: 0, y: 0))
            }
            let edited = boxes()
            save()
            require(!active && custom && boxes() == edited)
            let restored = try! JSONDecoder().decode(Geometry.self, from: JSONEncoder().encode(saved))
            require(restored == saved)
            begin()
            resetPreview()
            require(boxes() == initial)
            cancel()
            require(boxes() == edited)
            begin()
            resetPreview()
            save()
            require(!custom && boxes() == initial)
            require(
                app.timeWidget.ignoresMouseEvents && !app.compact.windows[0].ignoresMouseEvents
                    && !app.shelf.panel.ignoresMouseEvents)
            print("PASS independent move/resize, boundaries, save, restore, cancel and reset")
        }
    }

#endif

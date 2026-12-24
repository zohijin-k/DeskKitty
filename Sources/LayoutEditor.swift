import Cocoa

private let editorKey = "customWidgetFrames.v1"
private final class EditBar: NSPanel {
    override var canBecomeKey: Bool { true }
    weak var editor: LayoutEditor?
    override func sendEvent(_ e: NSEvent) {
        if e.type == .flagsChanged { editor?.updateModifiers(e.modifierFlags) }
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
        editor.startDrag()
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
            event.modifierFlags.contains(.shift), free: event.modifierFlags.contains(.option))
    }
    override func mouseUp(with event: NSEvent) {
        tracking = false
        needsDisplay = true
        editor?.stopDrag()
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
    private var legacy = Geometry()
    private var profiles = ScreenProfiles()
    private var displays = [WidgetDisplay]()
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
            legacy = layout.filter {
                [$0.value.minX, $0.value.minY, $0.value.width, $0.value.height].allSatisfy { $0.isFinite }
                    && $0.value.width > 0 && $0.value.height > 0
            }
        }
        if !testing, let data = prefs.data(forKey: ScreenProfiles.storageKey),
            let decoded = try? JSONDecoder().decode(ScreenProfiles.self, from: data)
        {
            profiles = decoded
        }
        super.init()
        selectDisplays()
    }

    // Never replace a user-saved placement with the temporary fallback used
    // during hot-plugging. Only an explicit edit updates this configuration.
    private func selectDisplays() {
        let current = WidgetDisplay.current()
        guard !current.isEmpty, current != displays else { return }
        displays = current
        saved = profiles.resolve(current) ?? legacy
        history = profiles.history(on: current)
    }

    func persist() {
        guard displays == WidgetDisplay.current(), !displays.isEmpty else { return }
        profiles.save(saved, on: displays, history: history)
        if !testing, let data = try? JSONEncoder().encode(profiles) {
            prefs.set(data, forKey: ScreenProfiles.storageKey)
        }
    }
    func window(_ key: Piece) -> NSWindow {
        switch key {
        case .terminal, .terminal2, .terminal3, .terminal4: return app.terminal(key).panel
        case .focus: return app.focus.panel
        case .today: return app.todo.panel
        case .clock: return app.timeWidget
        case .shelf: return app.shelf.panel
        case .garden, .monitor: return app.insights.row.windows[key.rawValue - 5]
        default: return app.compact.windows[key.rawValue - 1]
        }
    }
    /// Do not create the windows of closed terminals just to ask.
    func shown(_ key: Piece) -> Bool {
        key.isTerminal ? TerminalWindows.open.contains(key) : window(key).isVisible
    }
    func frame(_ key: Piece) -> R {
        if key.isTerminal { return app.terminal(key).compactFrame }
        let box = window(key).frame
        return key.isCard ? box.insetBy(dx: 8, dy: 4) : box
    }
    var area: R { NSScreen.screens.first?.visibleFrame ?? R(x: 0, y: 0, width: 1280, height: 720) }
    func areaFor(_ p: P) -> R {
        (NSScreen.screens.first { $0.frame.contains(p) }?.visibleFrame ?? area)
    }
    var shelfBase: NSSize {
        app.shelf.horizontal
            ? NSSize(width: CGFloat(16 + max(2, entries.count) * 118), height: stripHeight)
            : NSSize(width: 240, height: shelfHeight)
    }
    func bounded(_ key: Piece, _ proposed: R, within area: R) -> R {
        DisplayLayout.bounded(key, proposed, within: area, shelf: shelfBase, horizontal: app.shelf.horizontal)
    }

    /// Saved rectangles describe visible content. Add AppKit padding only here.
    func put(_ key: Piece, _ r: R) {
        let panel = window(key)
        let box = key.isCard ? r.insetBy(dx: -8, dy: -4) : r
        switch key {
        case .terminal, .terminal2, .terminal3, .terminal4: app.terminal(key).place(box)
        case .focus: app.focus.resize(box.size)
        case .today: app.todo.resize(box.size)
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
        if !key.isTerminal { panel.setFrameOrigin(box.origin) }
        covers[key]?.setFrame(r.insetBy(dx: -7, dy: -7), display: true)
        covers[key]?.contentView?.needsDisplay = true
    }
    func placeInsights(_ layout: Geometry) {
        let keys: [Piece] = [.garden, .monitor]
        let later: [Piece] = keys + Piece.terminals + [.focus, .today]
        let cal = frame(.calendar)
        let sky = frame(.weather)
        let region = areaFor(P(x: cal.midX, y: cal.midY)).insetBy(dx: 8, dy: 8)
        var occupied = Piece.allCases.filter {
            shown($0) && (!later.contains($0) || layout[$0] != nil)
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
            if shown(key) { occupied.append(target) }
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
    /// The terminal that is being opened and the one it was opened from.
    var newTerminal: (key: Piece, source: Piece)?

    /// Save the current spot of a widget that was placed automatically.
    func pin(_ key: Piece) {
        guard !active, saved[key] == nil else { return }
        saved[key] = frame(key)
        persist()
    }

    /// Runs last and in this order, so adding one of these never moves an existing widget.
    private func placeExtras(_ layout: Geometry) {
        let extra = TerminalWindows.open.filter { $0 != .terminal }
        var waiting = ([.focus, .today] + extra).filter { layout[$0] == nil }
        func place(_ key: Piece, below peer: Piece, _ sizes: [NSSize]) {
            guard waiting.contains(key) else { return }
            let near = frame(peer)
            let region = areaFor(P(x: near.midX, y: near.midY))
            let occupied = Piece.allCases.filter { !waiting.contains($0) && shown($0) }.map(frame)
            let choices = sizes.map { size in
                R(x: near.minX, y: near.minY - 16 - size.height, width: size.width, height: size.height)
            }
            let free = choices.lazy.compactMap {
                DisplayLayout.vacant($0, within: region, occupied: occupied)
            }.first
            // On a full screen a new terminal lies partly over the one it came from.
            let last = key.isTerminal ? near.offsetBy(dx: 28, dy: -28) : choices[0]
            put(key, free ?? bounded(key, last, within: region))
            waiting.removeAll { $0 == key }
        }
        place(.focus, below: .weather, [FocusView.reference, Piece.focus.minimum])
        place(
            .today, below: shown(.focus) ? .focus : .weather,
            [
                NSSize(width: 240, height: 240), NSSize(width: 216, height: 178),
                NSSize(width: 184, height: 124), Piece.today.minimum,
            ])
        for key in extra {
            let source = newTerminal?.key == key ? newTerminal!.source : .terminal
            place(
                key, below: source,
                [frame(source).size, NSSize(width: 320, height: 154), Piece.terminal.minimum])
        }
    }
    func restore() {
        let regions = NSScreen.screens.map { $0.visibleFrame }
        guard !regions.isEmpty else { return }
        if !active { selectDisplays() }
        let layout = active ? staged : saved
        let owners = active ? [:] : profiles.owners(displays)
        // Keep a widget on its own screen even if a resolution change means
        // its old coordinates now intersect another display.
        func regionFor(_ key: Piece, _ r: R) -> R? {
            if let owner = owners[key], let i = displays.firstIndex(where: { $0.id == owner }),
                regions.indices.contains(i)
            {
                return regions[i]
            }
            return DisplayLayout.region(for: r, screens: regions)
        }
        for (key, r) in layout where !key.isTerminal || shown(key) {
            guard let region = regionFor(key, r) else { continue }
            put(key, bounded(key, r, within: region))
        }
        placeInsights(layout)
        placeExtras(layout)
        // Leave intentional overlaps alone. Displaced widgets get a temporary
        // position, so plugging a monitor back in restores the user's arrangement.
        let visible = Piece.allCases.filter(shown)
        let displaced = visible.filter { key in
            let r = layout[key] ?? frame(key)
            let box = key.isCard ? r.insetBy(dx: -8, dy: -4) : r
            return regionFor(key, r)?.contains(box) != true
        }
        var occupied = visible.filter { !displaced.contains($0) }.map(frame)
        for key in displaced {
            let r = layout[key] ?? frame(key)
            guard let region = regionFor(key, r) else { continue }
            let clamped = bounded(key, r, within: region)
            let smaller = bounded(key, R(origin: clamped.origin, size: key.minimum), within: region)
            let target =
                DisplayLayout.vacant(clamped, within: region, occupied: occupied)
                ?? DisplayLayout.vacant(smaller, within: region, occupied: occupied) ?? clamped
            put(key, target)
            occupied.append(target)
        }
    }

    private var history = PushHistory()
    private var draftHistory = PushHistory()
    private var dragBase: Geometry?
    private var dragHistory = PushHistory()
    private var lastInput: (Piece, R, Int?, P)?
    private var motion: Timer?
    private var targets = Geometry()
    private let mode = NSPopUpButton(frame: .zero, pullsDown: false)
    var smart: Bool { !prefs.bool(forKey: "freePlacement") }

    func setSmart(_ enabled: Bool) {
        prefs.set(!enabled, forKey: "freePlacement")
        if active { hint() }
        app.rebuild()
    }
    @objc private func chooseMode(_ sender: NSPopUpButton) { setSmart(sender.indexOfSelectedItem == 0) }

    func startDrag() {
        finishMotion()
        var origin = staged
        // Reset preview intentionally has no saved frames yet.
        for key in covers.keys where origin[key] == nil { origin[key] = frame(key) }
        dragBase = origin
        dragHistory = draftHistory
        lastInput = nil
    }
    func updateModifiers(_ flags: NSEvent.ModifierFlags) {
        guard let (key, start, corner, delta) = lastInput else { return }
        drag(key, start, corner, delta, flags.contains(.shift), free: flags.contains(.option))
    }
    func stopDrag() {
        dragBase = nil
        lastInput = nil
        hint()
    }

    private func finishMotion() {
        motion?.invalidate()
        motion = nil
        for (key, destination) in targets { put(key, destination) }
        targets.removeAll()
    }

    private func stepMotion() {
        for (key, destination) in targets {
            let current = frame(key)
            let dx = destination.minX - current.minX
            let dy = destination.minY - current.minY
            if max(abs(dx), abs(dy)) <= 2 {
                put(key, destination)
                targets[key] = nil
            } else {
                put(key, current.offsetBy(dx: round(dx * 0.46), dy: round(dy * 0.46)))
            }
        }
        if targets.isEmpty { finishMotion() }
    }

    /// The dragged widget tracks the cursor. Peers follow the latest destination
    /// from their current position, with no queued animations or idle timer.
    private func preview(_ next: Geometry, root: Piece, animate: Bool) {
        for (key, r) in next where covers[key] != nil && staged[key] != r {
            if !animate || key == root || frame(key).size != r.size {
                targets[key] = nil
                put(key, r)
            } else {
                targets[key] = r
            }
        }
        staged = next
        if !targets.isEmpty && motion == nil {
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.stepMotion() }
            motion = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func resolve(
        _ key: Piece, start: R, proposal: R, in region: R,
        frames: Geometry, memory: inout PushHistory, automatic: Bool,
        snap: Bool, corner: Int?, proportional: Bool
    ) -> Geometry {
        var next = frames
        guard automatic else {
            memory.forget(key)
            next[key] = proposal
            return next
        }
        let local = frames.filter { piece, box in
            piece == key || (shown(piece) && region.contains(P(x: box.midX, y: box.midY)))
        }
        var base = memory.resting(key, in: local)
        if !region.contains(start) || !base.values.allSatisfy({ region.contains($0) }) { base = local }
        if !region.contains(start) { base[key] = proposal }
        let peers = Piece.allCases.compactMap { $0 == key ? nil : base[$0] }
        var requested =
            snap && proposal != start
            ? SmartLayout.snap(proposal, against: peers, corner: corner, proportional: proportional)
            : proposal
        if snap, let home = base[key], abs(home.minX - proposal.minX) <= 3,
            abs(home.minY - proposal.minY) <= 3, abs(home.width - proposal.width) <= 3,
            abs(home.height - proposal.height) <= 3, corner != nil
        {
            requested = home
        }
        let target = bounded(key, requested, within: region)
        guard
            let result = SmartLayout.fit(
                key, from: start, to: target, base: base, area: region,
                bound: { self.bounded(key, $0, within: region) })
        else { return frames }
        next.merge(result) { _, new in new }
        memory.record(key, base: base, result: result)
        return next
    }

    func resetPlacement(_ key: Piece) {
        history.forget(key)
        if saved.removeValue(forKey: key) != nil { persist() }
    }
    func preset(_ key: Piece, size: NSSize) {
        guard let start = saved[key] else { return }
        var r = start
        r.origin.y = r.maxY - size.height
        r.size = size
        let region = areaFor(P(x: start.midX, y: start.midY))
        var memory = history
        var frames = saved
        for item in Piece.allCases where shown(item) && frames[item] == nil {
            frames[item] = frame(item)
        }
        saved = resolve(
            key, start: start, proposal: bounded(key, r, within: region), in: region,
            frames: frames, memory: &memory, automatic: smart && !NSEvent.modifierFlags.contains(.option),
            snap: false, corner: 1, proportional: false)
        history = memory
        persist()
    }
    func resetAll() {
        history = PushHistory()
        saved.removeAll()
        persist()
        app.apply()
    }
    func drag(
        _ key: Piece, _ start: R, _ corner: Int?, _ delta: P, _ proportional: Bool = false, free: Bool = false
    ) {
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
        let base = dragBase ?? staged
        var memory = dragBase != nil ? dragHistory : draftHistory
        if dragBase != nil { lastInput = (key, start, corner, delta) }
        let region = areaFor(P(x: r.midX, y: r.midY))
        let next = resolve(
            key, start: start, proposal: r, in: region, frames: base, memory: &memory,
            automatic: smart && !free, snap: true, corner: corner,
            proportional: proportional || key == .clock || key == .shelf)
        draftHistory = memory
        dirty = true
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !testing
        preview(next, root: key, animate: animate)
        describe(key)
        if smart && free { info.stringValue = "⌥ 자유 배치" }
    }
    /// Only Save commits the preview to the active display profile.
    func begin() {
        guard !active else { return }
        for console in app.consoles.values { console.collapse() }
        app.dock.hide()
        active = true
        dirty = false
        staged = saved
        draftHistory = history
        for key in Piece.allCases where shown(key) {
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
    func hint() {
        mode.selectItem(at: smart ? 0 : 1)
        info.stringValue = smart ? "⌥ 누르는 동안 자유 배치" : "모서리를 끌어 크기 조절"
    }
    private func showBar() {
        let rect = R(x: round(area.midX - 274), y: area.minY + 16, width: 548, height: 52)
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
        mode.removeAllItems()
        mode.addItems(withTitles: ["스마트 배치", "자유 배치"])
        mode.frame = R(x: 12, y: 12, width: 124, height: 28)
        mode.target = self
        mode.action = #selector(chooseMode(_:))
        mode.setAccessibilityLabel("위젯 배치 방식")
        mode.toolTip = "스마트 배치에서는 주변 위젯이 자동으로 자리를 옮깁니다."
        base.addSubview(mode)
        info.frame = R(x: 144, y: 16, width: 186, height: 19)
        info.textColor = .white
        info.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        hint()
        base.addSubview(info)
        for (title, x, w, action) in [
            ("초기화", 335, 68, #selector(resetPreview)), ("취소", 405, 60, #selector(cancel)),
            ("완료", 467, 68, #selector(save)),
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
        finishMotion()
        stopDrag()
        draftHistory = PushHistory()
        staged.removeAll()
        app.arrange()
        app.shelf.place()
        placeInsights([:])
        placeExtras([:])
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
        finishMotion()
        stopDrag()
        active = false
        if commit && dirty && displays == WidgetDisplay.current() {
            saved = staged
            history = draftHistory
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
        private func checkSmartGesture() {
            guard testing, area.width >= 1460, area.height >= 790 else { return }
            let initial = saved
            let y = area.maxY - 24
            let x = area.minX + 32
            let first: Geometry = [
                .clock: R(x: x, y: y - 300, width: 581, height: 300),
                .calendar: R(x: x - 2, y: y - 376, width: 305, height: 60),
                .weather: R(x: x + 325, y: y - 376, width: 141, height: 62),
                .reminders: R(x: x - 1, y: y - 520, width: 289, height: 130),
            ]
            saved = first
            let second = NSScreen.screens.dropFirst().first?.visibleFrame
            let right = second ?? area
            let col = right.minX + (second == nil ? 880 : 32)
            var top = right.maxY - 24
            for key in [Piece.monitor, .garden, .terminal, .shelf, .focus] {
                let size = frame(key).size
                saved[key] = R(x: col, y: top - size.height, width: size.width, height: size.height)
                top -= size.height + 16
            }
            // Beside the column, because all six do not fit under each other.
            let small = Piece.today.minimum
            saved[.today] = R(
                x: right.maxX - 24 - small.width, y: right.maxY - 24 - small.height, width: small.width,
                height: small.height)
            persist()
            app.apply()
            let original = saved
            begin()
            precondition(smart && mode.indexOfSelectedItem == 0)
            precondition(
                info.intrinsicContentSize.width <= info.frame.width && mode.frame.maxX < info.frame.minX)
            startDrag()
            let clock = frame(.clock)
            drag(.clock, clock, 1, P(x: 193, y: -100))
            let pushed = staged
            for key in [Piece.calendar, .weather, .reminders] {
                precondition(frame(key) == first[key]!.offsetBy(dx: 0, dy: -100))
            }
            for key in [Piece.monitor, .garden, .terminal, .shelf, .focus, .today] {
                precondition(staged[key] == original[key])
            }
            preview(original, root: .clock, animate: true)
            stepMotion()
            let midway = frame(.calendar).minY
            precondition(midway > pushed[.calendar]!.minY && midway < first[.calendar]!.minY)
            preview(pushed, root: .clock, animate: true)
            for _ in 0..<20 where motion != nil { stepMotion() }
            precondition(motion == nil && frame(.calendar) == pushed[.calendar])
            updateModifiers(.option)
            precondition(frame(.calendar) == first[.calendar] && frame(.clock).intersects(frame(.calendar)))
            updateModifiers([])
            precondition(staged == pushed)
            drag(.clock, clock, 1, .zero)
            precondition(staged == original)
            drag(.clock, clock, 1, P(x: 193, y: -100))
            stopDrag()
            save()
            precondition(saved == pushed)
            let archive = try! JSONEncoder().encode(profiles)
            profiles = try! JSONDecoder().decode(ScreenProfiles.self, from: archive)
            history = profiles.history(on: displays)
            begin()
            startDrag()
            drag(.clock, frame(.clock), 1, P(x: -193, y: 100))
            precondition(staged == original)
            cancel()
            precondition(saved == pushed && frame(.calendar) == pushed[.calendar])
            preset(.clock, size: clock.size)
            app.apply()
            precondition(saved == original)
            begin()
            mode.selectItem(at: 1)
            chooseMode(mode)
            precondition(!smart && info.intrinsicContentSize.width <= info.frame.width)
            startDrag()
            drag(.clock, clock, 1, P(x: 193, y: -100))
            precondition(frame(.calendar) == first[.calendar])
            stopDrag()
            mode.selectItem(at: 0)
            chooseMode(mode)
            cancel()
            precondition(smart && saved == original)
            print("PASS interrupted animated preview, immediate preview, mode selector and rollback")
            history = PushHistory()
            saved = initial
            persist()
            app.apply()
            print("PASS smart drag, Option bypass, reverse, cancel, persisted preset and display isolation")
        }
        func runChecks() {
            guard testing else { return }
            ScreenProfiles.checkLayouts()
            func require(_ flag: Bool, _ line: Int = #line) {
                if !flag {
                    print("Editor test failure", line)
                    exit(44)
                }
            }
            func boxes() -> Geometry {
                Dictionary(uniqueKeysWithValues: Piece.allCases.filter(shown).map { ($0, frame($0)) })
            }
            SmartLayout.check()
            checkSmartGesture()
            let initial = boxes()
            setSmart(false)
            begin()
            require(active && covers.count == Piece.allCases.filter(shown).count && bar?.isVisible == true)
            for key in Piece.allCases where shown(key) {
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
                for other in Piece.allCases where other != key && shown(other) {
                    require(before[other] == frame(other))
                }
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
            setSmart(true)
            print("PASS independent move/resize, boundaries, save, restore, cancel and reset")
        }
    }

#endif

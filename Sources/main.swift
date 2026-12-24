import Cocoa

/// Owns the menu-bar lifecycle. A single timer drives widgets; the faster edge
/// poll is only responsible for the optional side Dock.
final class DeskApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var status: NSStatusItem!
    let clock = ClockView()
    lazy var insights = Insights()
    lazy var timeWidget = ClockPanel(clock, "clock")
    var consoles = [Piece: DeskConsole]()
    lazy var focus = FocusWidget()
    lazy var todo = TodoWidget()
    lazy var editor = LayoutEditor(self)
    lazy var dock = SideDock()
    lazy var compact = CompactRow()
    lazy var shelf = FolderShelf()
    lazy var reminderFeed = ReminderFeed(compact.cards[2])
    var meterCPU = CPU()
    var editing = false
    var tickTimer: Timer?, motionTimer: Timer?

    func applicationWillTerminate(_ note: Notification) {
        for console in consoles.values { console.stop() }
        todo.finish()
        if !testing { shelf.syncIcons([]) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        prefs.register(defaults: [
            "terminalOn": testing, "clock": true, "dock": true, "gardenOn": testing, "monitorOn": true,
            "glass": 50, "size": 125, "cornerGrid": true, "gridSize": 115, "shelfAtDock": true,
            "shelfBottomLeft": true, "shelf": true, "shelfBelow": true,
            "hideOriginals": false, "reminderDisplay": 0, "focusOn": true, FocusChime.key: true,
            "todayOn": testing,
        ])
        prefs.register(defaults: cardDefaults(prefs.object(forKey: "showCards")))
        configureEditMenu()
        guard !NSScreen.screens.isEmpty else { exit(2) }
        prefs.register(defaults: ["NSStatusItem Preferred Position DeskKittyMenu": 215.0])
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if !testing { status.autosaveName = "DeskKittyMenu" }
        status.button?.imageScaling = .scaleProportionallyDown
        status.button?.setAccessibilityLabel("DeskKitty")
        status.button?.image = DeskMark.menuIcon()
        status.button?.toolTip = "DeskKitty"
        shelf.clock = timeWidget
        shelf.clearCustom = { [weak self] in self?.editor.resetPlacement(.shelf) }
        shelf.changed = { [weak self] in self?.apply() }
        if !testing { reminderFeed.changed = { [weak self] in self?.rebuild() } }
        timeWidget.delegate = self
        _ = meterCPU.sample()
        if !testing { shelf.syncIcons([]) }
        apply()
        #if DESKKITTY_TESTS
            check()
        #else
            tickTimer = timer(1) { [weak self] in self?.refresh() }
            motionTimer = timer(1 / 24) { [weak self] in
                guard let self else { return }
                if !self.editor.active && prefs.bool(forKey: "dock") { self.dock.poll() }
            }
        #endif
    }

    func timer(_ rate: Double, _ action: @escaping () -> Void) -> Timer {
        let t = Timer(timeInterval: rate, repeats: true) { _ in action() }
        t.tolerance = rate * 0.07
        RunLoop.main.add(t, forMode: .common)
        return t
    }

    func refresh() {
        compact.refreshDate()
        todo.refreshDay()
        if !editor.active { shelf.rescan() }
        if !testing { reminderFeed.refresh() }
        if timeWidget.isVisible { clock.update(timeWidget.occlusionState.contains(.visible)) }
        insights.refresh(prefs.bool(forKey: "monitorOn") ? meterCPU.sample() : nil)
    }

    func arrange() {
        guard let f = NSScreen.screens.first?.visibleFrame else { return }
        let factor = cornerGrid ? prefs.double(forKey: "gridSize") / 100 : prefs.double(forKey: "size") / 100
        let requested: Double = (cornerGrid && factor == 0.82) ? 344.0 / 418.0 : factor
        let scale = max(
            0.1,
            min(
                requested, Double(f.width - 32 - gridRight) / 418,
                Double(f.height - max(80, clockTop + clockBottom + 1)) / 216))
        let size = NSSize(width: ceil(418 * scale), height: ceil(216 * scale))
        timeWidget.setContentSize(size)
        clock.style(scale, prefs.double(forKey: "glass") / 100)
        if cornerGrid {
            timeWidget.position(P(x: f.minX + 32, y: f.maxY - 21 - size.height))
        } else {
            timeWidget.position(
                P(x: round(f.midX - size.width / 2), y: max(f.minY + 12, f.maxY - 196 - size.height)))
        }
        timeWidget.keepInView()
        compact.place(timeWidget)
    }

    func windowDidMove(_ notification: Notification) {
        if editing {
            compact.place(timeWidget)
            if stripEnabled { shelf.place() }
        }
    }

    private var displayRefresh: DispatchWorkItem?
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        dock.hide()
        displayRefresh?.cancel()
        guard !NSScreen.screens.isEmpty else { return }
        if editor.active { editor.cancel() }
        // AppKit may move the windows again while the Dock and menu bar settle.
        let refresh = DispatchWorkItem { [weak self] in
            guard let self, !self.editor.active, !NSScreen.screens.isEmpty else { return }
            self.arrange()
            self.shelf.place()
            self.editor.restore()
            self.rebuild()
        }
        displayRefresh = refresh
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: refresh)
    }
    func apply() {
        arrange()
        clock.update(false)
        timeWidget.setup(editing)
        if !prefs.bool(forKey: "dock") { dock.hide() }
        shelf.setMode()
        for (i, key) in ["gardenOn", "monitorOn"].enumerated() {
            let panel = insights.row.windows[i]
            if prefs.bool(forKey: key) { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
        }
        focus.show(prefs.bool(forKey: "focusOn"))
        todo.show(prefs.bool(forKey: "todayOn"))
        editor.restore()
        showTerminals()
        if !testing { reminderFeed.refresh(true) }
        insights.refresh(meterCPU.sample())
        rebuild()
    }

}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = DeskApp()
app.delegate = delegate
app.run()

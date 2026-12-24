import Cocoa

/// Up to four independent terminals. Hiding the widget keeps every session.
/// Closing one window ends only that session.
enum TerminalWindows {
    static let key = "terminalWindows"
    static var list: [Piece] {
        let saved = prefs.array(forKey: key) as? [Int] ?? []
        let valid = Piece.terminals.filter { saved.contains($0.rawValue) }
        return valid.isEmpty ? [.terminal] : valid
    }
    static var open: [Piece] { prefs.bool(forKey: "terminalOn") ? list : [] }
    static var full: Bool { list.count == Piece.terminals.count }
    static func save(_ pieces: [Piece]) { prefs.set(pieces.map(\.rawValue), forKey: key) }
}

extension DeskApp {
    /// The first terminal, which also exists while the widget is off.
    var console: DeskConsole { terminal(.terminal) }

    func terminal(_ key: Piece) -> DeskConsole {
        if let console = consoles[key] { return console }
        let console = DeskConsole(key.label)
        console.add = { [weak self] in self?.addTerminal(beside: key) }
        console.close = { [weak self] in self?.closeTerminal(key) }
        consoles[key] = console
        return console
    }

    func showTerminals() {
        let open = TerminalWindows.open
        for key in open { terminal(key).setPeers(several: open.count > 1, full: TerminalWindows.full) }
        for key in Piece.terminals where open.contains(key) || consoles[key] != nil {
            terminal(key).show(open.contains(key))
        }
    }

    func addTerminal(beside source: Piece? = nil) {
        guard !editor.active else { return }
        guard prefs.bool(forKey: "terminalOn") else {
            prefs.set(true, forKey: "terminalOn")
            apply()
            return
        }
        let list = TerminalWindows.list
        guard let key = Piece.terminals.first(where: { !list.contains($0) }) else { return }
        editor.resetPlacement(key)
        TerminalWindows.save(list + [key])
        editor.newTerminal = (key, source ?? list[0])
        if let source { terminal(source).collapse() }
        apply()
        editor.newTerminal = nil
        // Keep the spot, so closing another window does not move this one.
        editor.pin(key)
        terminal(key).panel.orderFrontRegardless()
        terminal(key).focus()
    }

    func closeTerminal(_ key: Piece) {
        let list = TerminalWindows.list
        guard !editor.active, list.count > 1, list.contains(key) else { return }
        let console = terminal(key)
        if console.busy {
            let alert = NSAlert()
            alert.messageText = "실행 중인 명령이 있습니다"
            alert.informativeText = "이 터미널을 닫으면 명령을 중지합니다."
            alert.addButton(withTitle: "중지하고 닫기")
            alert.addButton(withTitle: "취소")
            guard testing || alert.runModal() == .alertFirstButtonReturn else { return }
        }
        // The remaining widgets keep their spots.
        for peer in Piece.terminals + [.focus, .today] where peer != key && editor.shown(peer) {
            editor.pin(peer)
        }
        console.stop()
        console.show(false)
        consoles[key] = nil
        TerminalWindows.save(list.filter { $0 != key })
        editor.resetPlacement(key)
        apply()
    }
}

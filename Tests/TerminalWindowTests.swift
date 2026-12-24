import Cocoa

extension DeskApp {
    func checkTerminals() {
        func require(_ ok: Bool, _ line: Int = #line) {
            if !ok {
                print("Terminal window check failed at line", line)
                exit(48)
            }
        }
        func frames() -> [Piece: NSRect] {
            Dictionary(
                uniqueKeysWithValues: Piece.allCases.filter(editor.shown).map { ($0, editor.frame($0)) })
        }
        func same(_ expected: [Piece: NSRect], _ line: Int = #line) {
            let now = frames()
            for key in Piece.allCases where now[key] != expected[key] {
                print(key.label, expected[key] as Any, now[key] as Any, NSScreen.screens[0].visibleFrame)
            }
            require(now == expected, line)
        }
        func wait(_ console: DeskConsole) {
            let end = Date().addingTimeInterval(4)
            while console.busy && Date() < end { CFRunLoopRunInMode(.defaultMode, 0.045, false) }
            require(!console.busy)
        }
        let before = frames()
        require(consoles.count == 1 && TerminalWindows.open == [.terminal])
        closeTerminal(.terminal)
        require(TerminalWindows.open == [.terminal] && console.panel.isVisible)

        for (i, key) in Piece.terminals.dropFirst().enumerated() {
            terminal(Piece.terminals[i]).addWindow()
            require(TerminalWindows.open.count == i + 2 && terminal(key).panel.isVisible)
            require(NSScreen.screens[0].visibleFrame.contains(editor.frame(key)))
            print(key.label, editor.frame(key))
        }
        let all = frames()
        require(before.allSatisfy { all[$0.key] == $0.value } && all.count == before.count + 3)
        require(Set(Piece.terminals.map { NSStringFromRect(all[$0]!) }).count == 4)
        for key in Piece.terminals { terminal(key).run("printf '예시 \(key.label)\\\\n'") }
        for key in Piece.terminals { wait(terminal(key)) }
        try? terminal(.terminal2).picture().write(to: URL(fileURLWithPath: "terminal-two.png"))
        console.addWindow()
        require(consoles.count == 4 && status.menu!.items[0].title.hasSuffix("\(all.count)개"))
        require(status.menu!.items[3].submenu!.item(withTitle: "새 터미널 창")?.isEnabled == false)
        print("PASS four terminals, limit and unmoved neighbours")

        // Sessions are independent, and hiding the widget keeps them.
        let second = terminal(.terminal2)
        console.run("cd /private/tmp")
        second.run("cd /usr && sleep 0.4")
        require(console.busy && second.busy)
        wait(console)
        wait(second)
        require(console.folder.path == "/private/tmp" && second.folder.path == "/usr")
        prefs.set(false, forKey: "terminalOn")
        apply()
        require(consoles.values.allSatisfy { !$0.panel.isVisible })
        require(frames().count == before.count - 1)
        addTerminal()
        require(TerminalWindows.open.count == 4 && terminal(.terminal2) === second)
        same(all)
        require(second.folder.path == "/usr" && second.panel.isVisible)

        // Closing one ends only its command and leaves the others in place.
        let third = terminal(.terminal3)
        third.run("sleep 20")
        second.run("sleep 0.5; pwd")
        third.closeWindow()
        wait(third)
        require(second.busy && !third.panel.isVisible && consoles[.terminal3] == nil)
        wait(second)
        same(all.filter { $0.key != .terminal3 })
        closeTerminal(.terminal)
        require(TerminalWindows.open == [.terminal2, .terminal4])
        same(all.filter { $0.key != .terminal3 && $0.key != .terminal })
        editor.begin()
        editor.cancel()
        closeTerminal(.terminal2)
        require(TerminalWindows.open == [.terminal4])
        addTerminal()
        closeTerminal(.terminal4)
        require(TerminalWindows.open == [.terminal] && !editor.shown(.terminal4))
        editor.resetAll()
        same(before)
        require(!editor.custom)
        print("PASS separate folders and commands, hide and show, close one terminal")
    }
}

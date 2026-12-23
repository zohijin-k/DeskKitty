import Cocoa

final class Choice: NSMenuItem {
    var handler: () -> Void
    init(_ name: String, _ checked: Bool, _ action: @escaping () -> Void) {
        handler = action
        super.init(title: name, action: #selector(performChoice), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }
    required init(coder: NSCoder) { fatalError() }
    @objc func performChoice() { handler() }
}

extension DeskApp {
    /// Accessory apps do not get an Edit menu from a storyboard. Install the
    /// responder-chain actions so paste and select-all work in the account field.
    func configureEditMenu() {
        let main = NSMenu()
        let item = NSMenuItem()
        main.addItem(item)
        let edit = NSMenu(title: "편집")
        item.submenu = edit
        for (title, action, key) in [
            ("잘라내기", #selector(NSText.cut(_:)), "x"), ("복사", #selector(NSText.copy(_:)), "c"),
            ("붙여넣기", #selector(NSText.paste(_:)), "v"), ("전체 선택", #selector(NSText.selectAll(_:)), "a"),
        ] {
            edit.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }

    func rebuild() {
        let menu = NSMenu()
        let title = NSMenuItem(title: "DeskKitty", action: nil, keyEquivalent: "")
        menu.addItem(title)
        func add(_ t: String, _ checked: Bool = false, _ action: @escaping () -> Void) {
            menu.addItem(Choice(t, checked, action))
        }

        func submenu(_ name: String, _ key: String, _ values: [Int]) {
            let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for n in values {
                sub.addItem(
                    Choice("\(n)%", prefs.integer(forKey: key) == n) { [weak self] in
                        if key == "gridSize" || key == "size" {
                            let factor = key == "gridSize" && n == 82 ? 344.0 / 418.0 : Double(n) / 100
                            self?.editor.preset(
                                .clock, size: NSSize(width: ceil(418 * factor), height: ceil(216 * factor)))
                        }
                        prefs.set(n, forKey: key)
                        self?.apply()
                    })
            }
            item.submenu = sub
            menu.addItem(item)
        }
        if editor.active {
            add("편집 완료") { [weak self] in self?.editor.save() }
            add("편집 취소") { [weak self] in self?.editor.cancel() }
            add("기본 배치 미리보기") { [weak self] in self?.editor.resetPreview() }
            menu.addItem(.separator())
            for key in Piece.allCases where editor.window(key).isVisible {
                add(key.label + " 앞으로 가져오기") { [weak self] in self?.editor.bringForward(key) }
            }
            status.menu = menu
            return
        }
        menu.addItem(optionsMenu())
        add("위젯 자유 편집…") { [weak self] in
            guard let self else { return }
            if self.editing {
                self.editing = false
                self.apply()
            }
            self.editor.begin()
        }
        menu.items.last?.image = NSImage(
            systemSymbolName: "arrow.up.left.and.arrow.down.right", accessibilityDescription: nil)
        if editor.custom {
            add("자유 배치 초기화") { [weak self] in self?.editor.resetAll() }
        }
        menu.addItem(.separator())
        for (name, key) in [("GitHub 잔디", "gardenOn"), ("시스템 모니터", "monitorOn"), ("터미널", "terminalOn")] {
            add(name, prefs.bool(forKey: key)) { [weak self] in
                if key == "gardenOn" && Profile.login.isEmpty {
                    self?.chooseGitHub()
                    return
                }
                prefs.set(!prefs.bool(forKey: key), forKey: key)
                self?.apply()
            }
        }
        if prefs.bool(forKey: "gardenOn") {
            add("GitHub 잔디 새로고침") { [weak self] in self?.insights.fetch(true) }
        }
        menu.addItem(.separator())
        add("슬림 위젯 3개", prefs.bool(forKey: "showCards")) { [weak self] in
            prefs.set(!prefs.bool(forKey: "showCards"), forKey: "showCards")
            self?.apply()
        }
        let modeMenu = NSMenu()
        let display = NSMenuItem(title: "미리 알림 미리보기", action: nil, keyEquivalent: "")
        for (i, t) in ["바로가기만", "남은 개수만", "개수와 제목 2개", "개수와 제목 3개", "개수와 제목 4개", "개수와 제목 5개"].enumerated() {
            modeMenu.addItem(
                Choice(t, prefs.integer(forKey: "reminderDisplay") == i) { [weak self] in
                    prefs.set(i, forKey: "reminderDisplay")
                    self?.apply()
                })
        }
        if !testing && !reminderFeed.authorized {
            modeMenu.addItem(.separator())
            modeMenu.addItem(
                Choice("미리 알림 접근 설정 열기…", false) {
                    NSWorkspace.shared.open(
                        URL(
                            string:
                                "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
                })
        }
        display.submenu = modeMenu
        menu.addItem(display)
        add("날씨 제공 · Open-Meteo") {
            NSWorkspace.shared.open(URL(string: "https://open-meteo.com/")!)
        }
        add("플립 시계", prefs.bool(forKey: "clock")) { [weak self] in
            prefs.set(!prefs.bool(forKey: "clock"), forKey: "clock")
            self?.editing = false
            self?.apply()
        }
        add("왼쪽 위 2×2 배치", cornerGrid) { [weak self] in
            prefs.set(!cornerGrid, forKey: "cornerGrid")
            self?.editing = false
            self?.editor.resetAll()
        }
        submenu(
            "시계 크기", cornerGrid ? "gridSize" : "size", [60, 75, 82, 88, 90, 100, 115, 125, 130, 150, 180])
        if cornerGrid {
            let sizes = NSMenuItem(title: "위젯별 크기", action: nil, keyEquivalent: "")
            let choices = NSMenu()
            for i in [2, 1, 0] {
                let kind = NSMenuItem(title: tileNames[i], action: nil, keyEquivalent: "")
                let values = NSMenu()
                for (idx, size) in CardLayout.options[i].enumerated() {
                    let name =
                        ["작게", "중간", "크게"][idx] + "   " + String(Int(size.width)) + " × "
                        + String(Int(size.height))
                    values.addItem(
                        Choice(name, size == CardLayout.size(i)) { [weak self] in
                            self?.editor.preset(Piece(rawValue: i + 1)!, size: size)
                            prefs.set(idx, forKey: CardLayout.keys[i])
                            self?.apply()
                        })
                }
                kind.submenu = values
                choices.addItem(kind)
            }
            sizes.submenu = choices
            menu.addItem(sizes)
        }
        submenu("시계 배경 불투명도", "glass", [10, 25, 40, 50, 65, 80, 100])
        if !editor.custom {
            add(editing ? "시계 위치 고정하기" : "시계 위치 옮기기", editing) { [weak self] in
                prefs.set(true, forKey: "clock")
                self?.editing.toggle()
                self?.apply()
            }
        }
        add("기본 위치로 되돌리기") { [weak self] in
            prefs.removeObject(forKey: self?.timeWidget.positionKey ?? "clockPosition")
            self?.editing = false
            self?.editor.resetAll()
        }
        menu.addItem(.separator())
        add("폴더 보관함", prefs.bool(forKey: "shelf")) { [weak self] in
            prefs.set(!prefs.bool(forKey: "shelf"), forKey: "shelf")
            self?.apply()
        }
        add("보관함에 폴더 추가…") { [weak self] in self?.shelf.chooseFolders() }
        if let list = shelf.listMenu() { menu.addItem(list) }
        let shelfChoices = NSMenu()
        let choosePlace = NSMenuItem(title: "보관함 위치", action: nil, keyEquivalent: "")
        shelfChoices.addItem(
            Choice("왼쪽 아래 가로", shelf.bottomLeft) { [weak self] in self?.shelf.dockPosition(left: true) })
        shelfChoices.addItem(
            Choice("Dock 위 중앙", shelf.aboveDock && !shelf.bottomLeft) { [weak self] in
                self?.shelf.dockPosition()
            })
        shelfChoices.addItem(
            Choice("시계 아래 가로", shelf.belowClock) { [weak self] in self?.shelf.followClock() })
        for left in [true, false] {
            let title = left ? "왼쪽 위 세로" : "오른쪽 세로 · 한 칸 비우기"
            shelfChoices.addItem(Choice(title, false) { [weak self] in self?.shelf.snap(left: left) })
        }
        choosePlace.submenu = shelfChoices
        menu.addItem(choosePlace)
        add("왼쪽 보조 Dock", prefs.bool(forKey: "dock")) { [weak self] in
            prefs.set(!prefs.bool(forKey: "dock"), forKey: "dock")
            self?.apply()
        }
        menu.addItem(.separator())
        add("버그 기록…") { BugNotes.show() }
        add("기록 폴더 열기") {
            do {
                try FileManager.default.createDirectory(
                    at: BugNotes.folder, withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700])
                NSWorkspace.shared.open(BugNotes.folder)
            } catch { NSAlert(error: error).runModal() }
        }
        add("원본 폴더 아이콘 복구") { [weak self] in
            guard let self else { return }
            prefs.set(false, forKey: "hideOriginals")
            self.shelf.syncIcons([])
            self.apply()
            if self.shelf.recoveryPending {
                let alert = NSAlert()
                alert.messageText = "일부 폴더를 복구하지 못했습니다"
                alert.informativeText = "바탕화면 접근 권한과 폴더 위치를 확인한 뒤 다시 시도하세요. 확인되지 않은 폴더는 변경하지 않았습니다."
                alert.runModal()
            }
        }
        menu.addItem(.separator())
        add("DeskKitty 종료") { NSApp.terminate(nil) }
        menu.items.last?.keyEquivalent = "q"
        status.menu = menu
    }

}

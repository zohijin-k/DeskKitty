import Cocoa

/// Only the summary is custom. macOS handles tracking, keyboard navigation,
/// checkmarks, submenus and contrast for the three command rows.
private final class WidgetSummary: NSView {
    init(title: String, color: NSColor) {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        label.textColor = .labelColor
        label.maximumNumberOfLines = 1
        label.sizeToFit()
        let width = max(254, ceil(label.frame.width) + 60)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 44))
        let rect = bounds.insetBy(dx: 5, dy: 4)
        if #available(macOS 26, *),
            !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency,
            !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast,
            let glassType = NSClassFromString("NSGlassEffectView") as? NSView.Type,
            glassType.instancesRespond(to: NSSelectorFromString("setCornerRadius:"))
        {
            let glass = glassType.init(frame: rect)
            glass.setValue(18.0, forKey: "cornerRadius")
            glass.autoresizingMask = [.width]
            addSubview(glass)
        }
        let content = NSView(frame: rect)
        content.wantsLayer = true
        content.autoresizingMask = [.width]
        let indicator = NSImageView(frame: NSRect(x: 12, y: 12, width: 12, height: 12))
        indicator.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [color]))
        content.addSubview(indicator)
        label.frame = NSRect(
            x: 32, y: floor((36 - label.frame.height) / 2), width: rect.width - 42,
            height: label.frame.height)
        content.addSubview(label)
        addSubview(content)
    }
    required init?(coder: NSCoder) { nil }
}

extension NSMenu {
    @discardableResult
    fileprivate func command(
        _ title: String, symbol: String? = nil, checked: Bool = false,
        action: @escaping () -> Void
    ) -> NSMenuItem {
        let row = Choice(title, checked, action)
        if let symbol { row.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        addItem(row)
        return row
    }

    fileprivate func group(_ title: String, _ symbol: String) -> NSMenu {
        let row = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        row.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        let child = NSMenu(title: title)
        row.submenu = child
        addItem(row)
        return child
    }
}

extension DeskApp {
    func rebuild() {
        let menu = NSMenu(title: "DeskKitty")
        menu.autoenablesItems = false
        let visible = Piece.allCases.filter(editor.shown)
        let editingLayout = editor.active
        let detail = editingLayout ? "배치 편집 중" : (visible.isEmpty ? "위젯 꺼짐" : "위젯 \(visible.count)개")
        let title = "DeskKitty  ·  " + detail
        let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        header.view = WidgetSummary(
            title: title,
            color: editingLayout ? .systemBlue : (visible.isEmpty ? .systemGray : .systemGreen))
        header.setAccessibilityLabel(title)
        menu.addItem(header)
        menu.addItem(.separator())
        if editingLayout {
            menu.command("편집 완료", symbol: "checkmark.circle") { [weak self] in self?.editor.save() }
            menu.command("편집 취소", symbol: "xmark.circle") { [weak self] in self?.editor.cancel() }
            let more = menu.group("더 보기", "ellipsis.circle")
            more.command("기본 배치 미리보기", symbol: "rectangle.3.group") { [weak self] in
                self?.editor.resetPreview()
            }
            if !visible.isEmpty { more.addItem(.separator()) }
            for key in visible {
                more.command(key.label + " 앞으로 가져오기") { [weak self] in self?.editor.bringForward(key) }
            }
        } else {
            menu.command("위젯 자유 편집…", symbol: "rectangle.3.group") { [weak self] in
                guard let self else { return }
                if self.editing {
                    self.editing = false
                    self.apply()
                }
                self.editor.begin()
            }.isEnabled = !visible.isEmpty
            let widgets = menu.group("위젯 관리", "slider.horizontal.3")
            configureWidgets(widgets)
            let more = menu.group("더 보기", "ellipsis.circle")
            configureMore(more)
        }
        status.menu = menu
    }

    private func configureWidgets(_ menu: NSMenu) {
        for (name, key) in [
            ("플립 시계", "clock"), ("날씨", cardKeys[0]), ("달력", cardKeys[1]),
            ("미리 알림", cardKeys[2]),
            ("GitHub 잔디", "gardenOn"), ("시스템 모니터", "monitorOn"),
            ("터미널", "terminalOn"), ("포모도로", "focusOn"), ("To do list", "todayOn"),
            ("폴더 보관함", "shelf"),
            ("왼쪽 보조 Dock", "dock"),
        ] {
            menu.command(name, checked: prefs.bool(forKey: key)) { [weak self] in
                if key == "gardenOn" && Profile.login.isEmpty && !prefs.bool(forKey: key) {
                    self?.chooseGitHub()
                    return
                }
                prefs.set(!prefs.bool(forKey: key), forKey: key)
                if key == "clock" { self?.editing = false }
                self?.apply()
            }
        }
        menu.addItem(.separator())
        let settings = optionsMenu()
        settings.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)
        menu.addItem(settings)
        configureLayout(menu.group("크기와 배치", "rectangle.expand.vertical"))
        configureFolders(menu.group("보관함 관리", "folder"))

        let modeMenu = NSMenu()
        let display = NSMenuItem(title: "미리 알림 미리보기", action: nil, keyEquivalent: "")
        for (i, t) in ReminderList.choices.enumerated() {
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
        display.image = NSImage(systemSymbolName: "checklist", accessibilityDescription: nil)
        display.submenu = modeMenu
        menu.addItem(display)
        menu.command("포모도로 알림음", symbol: "bell", checked: prefs.bool(forKey: FocusChime.key)) {
            [weak self] in
            let enabled = !prefs.bool(forKey: FocusChime.key)
            prefs.set(enabled, forKey: FocusChime.key)
            if enabled && !testing { FocusChime.rest.play() }
            self?.rebuild()
        }
        menu.command("새 터미널 창", symbol: "terminal") { [weak self] in
            DispatchQueue.main.async { self?.addTerminal() }
        }.isEnabled = !TerminalWindows.full || !prefs.bool(forKey: "terminalOn")
        if prefs.bool(forKey: "todayOn") {
            menu.command("To do list 분류 추가…", symbol: "cat") { [weak self] in
                DispatchQueue.main.async { self?.todo.addGroup() }
            }
        }
    }

    private func configureLayout(_ menu: NSMenu) {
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
        let placement = menu.group("배치 방식", "square.grid.2x2")
        for (title, automatic) in [("스마트 배치", true), ("자유 배치", false)] {
            placement.command(title, checked: editor.smart == automatic) { [weak self] in
                self?.editor.setSmart(automatic)
            }
        }
        menu.addItem(.separator())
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
        menu.addItem(.separator())
        if editor.custom {
            add("자유 배치 초기화") { [weak self] in self?.editor.resetAll() }
        }
        add("기본 위치로 되돌리기") { [weak self] in
            prefs.removeObject(forKey: self?.timeWidget.positionKey ?? "clockPosition")
            self?.editing = false
            self?.editor.resetAll()
        }
    }

    private func configureFolders(_ menu: NSMenu) {
        menu.command("폴더 추가…", symbol: "folder.badge.plus") { [weak self] in self?.shelf.chooseFolders()
        }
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
        menu.addItem(.separator())
        menu.command("원본 폴더 아이콘 복구", symbol: "arrow.uturn.backward") { [weak self] in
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
    }
    private func configureMore(_ menu: NSMenu) {
        if prefs.bool(forKey: "gardenOn") {
            menu.command("GitHub 잔디 새로고침", symbol: "arrow.clockwise") { [weak self] in
                self?.insights.fetch(true)
            }
        }
        menu.command("날씨 제공 · Open-Meteo", symbol: "cloud.sun") {
            NSWorkspace.shared.open(URL(string: "https://open-meteo.com/")!)
        }
        menu.addItem(.separator())
        menu.command("버그 기록…", symbol: "square.and.pencil") { BugNotes.show() }
        menu.command("기록 폴더 열기", symbol: "folder") {
            do {
                try FileManager.default.createDirectory(
                    at: BugNotes.folder, withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700])
                NSWorkspace.shared.open(BugNotes.folder)
            } catch { NSAlert(error: error).runModal() }
        }
        menu.addItem(.separator())
        menu.command("DeskKitty 종료", symbol: "power") { NSApp.terminate(nil) }.keyEquivalent = "q"
    }
}

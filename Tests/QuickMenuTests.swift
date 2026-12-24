import Cocoa

extension DeskApp {
    func checkQuickMenu() {
        guard testing, let menu = status.menu else { return }
        precondition(menu.items.count == 5 && menu.items[1].isSeparatorItem)
        precondition(menu.items[0].title == "DeskKitty  ·  위젯 10개")
        precondition(menu.items[0].view?.frame.size == NSSize(width: 254, height: 44))
        precondition(menu.items.suffix(3).map(\.title) == ["위젯 자유 편집…", "위젯 관리", "더 보기"])
        precondition(menu.items.suffix(3).allSatisfy { $0.image != nil })
        let widgets = menu.items[3].submenu!
        let extras = menu.items[4].submenu!
        let folders = widgets.item(withTitle: "보관함 관리")!.submenu!
        let layout = widgets.item(withTitle: "크기와 배치")!.submenu!
        precondition(folders.item(withTitle: "원본 폴더 아이콘 복구")?.action != nil)
        precondition(layout.item(withTitle: "시계 배경 불투명도")?.submenu != nil)
        precondition(widgets.item(withTitle: "미리 알림 미리보기")?.submenu != nil)
        precondition(extras.item(withTitle: "버그 기록…")?.action != nil)
        precondition(extras.item(withTitle: "DeskKitty 종료")?.keyEquivalent == "q")
        precondition(widgets.item(withTitle: "위젯 설정")?.submenu?.item(withTitle: "날씨 지역") != nil)
        precondition(layout.item(withTitle: "배치 방식")?.submenu?.item(withTitle: "스마트 배치")?.state == .on)
        precondition(
            widgets.item(withTitle: "미리 알림 미리보기")?.submenu?.item(withTitle: "위젯 높이에 맞춤")?.state == .off)
        for expected in [false, true] {
            let row = status.menu!.items[3].submenu!.item(withTitle: "포모도로 알림음") as! Choice
            precondition(row.state == (expected ? .off : .on))
            row.performChoice()
            precondition(prefs.bool(forKey: FocusChime.key) == expected)
        }
        func flip(_ title: String) {
            (status.menu!.items[3].submenu!.item(withTitle: title) as! Choice).performChoice()
        }
        let pieces = Piece.allCases.filter(editor.shown)
        for (i, title) in ["날씨", "달력", "미리 알림"].enumerated() {
            let before = pieces.map { editor.frame($0) }
            flip(title)
            for j in 0..<3 { precondition(compact.windows[j].isVisible == (i != j)) }
            precondition(status.menu!.items[0].title.hasSuffix("9개") && cardsOn)
            precondition(status.menu!.items[3].submenu!.item(withTitle: title)?.state == .off)
            precondition(pieces.map { editor.frame($0) } == before)
            flip(title)
            precondition(
                compact.windows[i].isVisible
                    && pieces.map { editor.frame($0) } == before)
        }
        for title in ["날씨", "달력", "미리 알림"] { flip(title) }
        precondition(!cardsOn && status.menu!.items[0].title.hasSuffix("7개"))
        for title in ["날씨", "달력", "미리 알림"] { flip(title) }
        precondition(cardDefaults(nil).values.allSatisfy { $0 as? Bool == true })
        precondition(cardDefaults(true).values.allSatisfy { $0 as? Bool == true })
        precondition(
            cardDefaults(false).count == 3 && cardDefaults(false).values.allSatisfy { $0 as? Bool == false })
        print("PASS separate weather, calendar and reminders switches, stable neighbours and old setting")
        let toggle = status.menu!.items[3].submenu!.item(withTitle: "시스템 모니터") as! Choice
        toggle.performChoice()
        precondition(status.menu!.items[0].title.hasSuffix("9개"))
        (status.menu!.items[3].submenu!.item(withTitle: "시스템 모니터") as! Choice).performChoice()
        precondition(status.menu!.items[0].title.hasSuffix("10개"))
        (status.menu!.items[2] as! Choice).performChoice()
        precondition(editor.active && status.menu!.items[0].title.contains("편집 중"))
        precondition(status.menu!.items[4].submenu!.numberOfItems == 12)
        (status.menu!.items[3] as! Choice).performChoice()
        precondition(!editor.active && status.menu!.numberOfItems == 5)
        print("PASS compact menu, header, toggles, edit/cancel, submenus and quit shortcut")
    }
}

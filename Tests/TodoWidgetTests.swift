import Cocoa

/// Invented examples only.
func sampleTodo() -> TodoList {
    var list = TodoList()
    let study = list.addGroup("학교 공부")
    let plants = list.addGroup("식물 관찰")
    list.addGroup("수영")
    list.add("과학사 책 읽기", to: study)
    list.add("발표 자료 만들기", to: study)
    let moss = list.add("이끼 사진 정리", to: plants)!
    list.add("관찰 일지 쓰기", to: plants)
    list.toggle(moss)
    return list
}

extension TodoWidget {
    func check() {
        func require(_ ok: Bool, _ line: Int = #line) {
            if !ok {
                print("To-do check failed at line", line)
                exit(47)
            }
        }
        func click(_ rect: NSRect, release: NSPoint? = nil) {
            for (kind, p) in [
                (NSEvent.EventType.leftMouseDown, NSPoint(x: rect.midX, y: rect.midY)),
                (.leftMouseUp, release ?? NSPoint(x: rect.midX, y: rect.midY)),
            ] {
                let event = NSEvent.mouseEvent(
                    with: kind, location: view.convert(p, to: nil), modifierFlags: [], timestamp: 0,
                    windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                )!
                if kind == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
            }
        }
        func spot(_ target: TodoCard.Target) -> NSRect? { view.spots().first { $0.target == target }?.rect }
        func button(_ name: String) -> NSButton {
            func find(_ view: NSView) -> NSButton? {
                if let b = view as? NSButton, !b.isHidden, b.accessibilityLabel() == name { return b }
                return view.subviews.lazy.compactMap(find).first
            }
            guard let found = find(window.panel.contentView!) else {
                print("Missing button", name)
                exit(47)
            }
            return found
        }
        func fields() -> [TitleField] { window.rows.subviews.compactMap { $0 as? TitleField } }

        let size = view.frame.size
        require(store.list.items.isEmpty && view.spots().isEmpty && view.acceptsFirstMouse(for: nil))
        click(view.tile)
        require(window.panel.isVisible && fields().isEmpty)
        window.input.stringValue = "분류 없는 일"
        window.input.sendAction(window.input.action, to: window.input.target)
        require(store.list.items.map(\.title) == ["분류 없는 일"] && window.input.stringValue.isEmpty)
        window.input.sendAction(window.input.action, to: window.input.target)
        require(store.list.items.count == 1 && fields().count == 1)
        window.addGroup("학교 공부")
        window.addGroup("학교 공부")
        let study = store.list.groups[0].id
        require(store.list.groups.count == 1 && window.target == study)
        window.input.stringValue = "과학사 책 읽기"
        button("할 일 추가").performClick(nil)
        let book = store.list.items[1]
        require(book.group == study && fields().map(\.stringValue) == ["과학사 책 읽기", "분류 없는 일"])
        print("PASS to-do window, adding with and without a category")

        // The check box works on the widget and leaves the item where it is.
        let box = spot(.item(book.id))!
        click(box)
        require(store.list.items[1].done != nil && spot(.item(book.id)) == box)
        require(fields()[0].isEditable == false)
        click(box, release: NSPoint(x: view.tile.midX, y: view.tile.minY + 12))
        require(store.list.items[1].done != nil)
        button("과학사 책 읽기 완료 취소").performClick(nil)
        require(store.list.items[1].done == nil)
        window.panel.performClose(nil)
        require(!window.panel.isVisible)
        click(spot(.add(study))!)
        require(window.panel.isVisible && window.target == study)
        print("PASS check box and plus button on the widget")

        // An unfinished edit is kept when another button rebuilds the rows.
        window.panel.makeFirstResponder(fields()[0])
        let editor = window.panel.firstResponder as! NSTextView
        editor.string = "과학사 책 2장 읽기"
        editor.didChangeText()
        button("분류 없는 일 삭제").performClick(nil)
        require(store.list.items.map(\.title) == ["과학사 책 2장 읽기"])
        require(fields().map(\.stringValue) == ["과학사 책 2장 읽기"])
        window.panel.makeFirstResponder(fields()[0])
        (window.panel.firstResponder as! NSTextView).string = "   "
        finish()
        require(store.list.items[0].title == "과학사 책 2장 읽기")
        window.panel.makeFirstResponder(fields()[0])
        (window.panel.firstResponder as! NSTextView).string = "취소할 제목"
        window.panel.firstResponder!.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        require(store.list.items[0].title == "과학사 책 2장 읽기" && window.panel.isVisible)
        let menu = window.groupMenu(store.list.groups[0])
        require(!menu.item(withTitle: "위로")!.isEnabled && !menu.item(withTitle: "아래로")!.isEnabled)
        (menu.item(withTitle: "색")!.submenu!.item(withTitle: "민트") as! Choice).performChoice()
        require(store.list.groups[0].color == 0xa9ecdd)
        (menu.item(withTitle: "분류 삭제 (할 일은 남김)") as! Choice).performChoice()
        require(store.list.groups.isEmpty && store.list.items.count == 1 && window.target == nil)
        print("PASS edited titles, cancel, category color and deletion")

        // The category sheet: blank and repeated names, a chosen color, cancel and renaming.
        func ask() -> TodoGroupSheet { window.panel.attachedSheet as! TodoGroupSheet }
        func type(_ text: String) {
            ask().field.stringValue = text
            ask().controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        }
        store.change { $0 = sampleTodo() }
        window.newGroup()
        window.newGroup()
        require(ask().tint == 0xc9b3ff && ask().firstResponder is NSTextView)
        ask().finish()
        type("  수영 ")
        ask().finish()
        require(window.panel.attachedSheet != nil && store.list.groups.count == 3)
        render("todo-group-repeated.png", ask())
        type("장보기")
        ask().pick(0xffdf92)
        (ask().firstResponder as! NSTextView).setSelectedRange(NSRange(location: 3, length: 0))
        render("todo-group.png", ask())
        ask().finish()
        require(window.panel.attachedSheet == nil && store.list.groups.last!.name == "장보기")
        require(store.list.groups.last!.color == 0xffdf92 && window.target == store.list.groups.last!.id)
        window.newGroup()
        type("취소할 분류")
        ask().performClose(nil)
        require(window.panel.attachedSheet == nil && window.panel.isVisible && store.list.groups.count == 4)
        (window.groupMenu(store.list.groups[2]).item(withTitle: "이름과 색 바꾸기…") as! Choice).performChoice()
        require(ask().field.stringValue == "수영" && ask().tint == 0x9bcbff)
        type(String(repeating: "가", count: 25))
        require(ask().field.stringValue.count == TodoList.nameLength)
        type("달리기")
        ask().pick(0xa9ecdd)
        ask().finish()
        require(store.list.groups[2].name == "달리기" && store.list.groups[2].color == 0xa9ecdd)
        print("PASS category sheet, colors, repeated names, cancel and renaming")

        // Shortcuts, also with the characters a Korean layout reports.
        window.input.stringValue = "붙여 넣을 글"
        window.panel.makeFirstResponder(window.input)
        func shortcut(_ key: String, _ plain: String, _ code: UInt16) -> Bool {
            window.panel.performKeyEquivalent(
                with: NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                    windowNumber: window.panel.windowNumber, context: nil, characters: key,
                    charactersIgnoringModifiers: plain, isARepeat: false, keyCode: code)!)
        }
        (window.panel.firstResponder as! NSTextView).setSelectedRange(NSRange(location: 0, length: 0))
        require(shortcut("a", "ㅁ", 0))
        require((window.panel.firstResponder as! NSTextView).selectedRange().length == 7)
        require(shortcut("w", "ㅈ", 13) && !window.panel.isVisible)
        window.input.stringValue = ""

        // Sample pictures, scrolling, yesterday's items and long titles.
        store.change { $0 = sampleTodo() }
        open()
        render("todo-window.png")
        require(!view.spots().isEmpty)
        store.change { list in
            for i in 1...12 { list.add("긴 목록 \(i)", to: list.groups[2].id) }
            list.add(String(repeating: "아주 긴 제목도 창 안에서 줄바꿈으로 끝까지 보입니다. ", count: 4))
            let old = list.add("어제 끝낸 일")!
            list.edit(old) { $0.done = Date().addingTimeInterval(-86400) }
        }
        let last = store.list.items[store.list.items.count - 3].id
        require(spot(.item(last)) == nil && spot(.item(store.list.items.last!.id)) == nil)
        view.scroll(-10_000)
        require(view.offset > 0 && spot(.item(last)) != nil)
        view.scroll(10_000)
        require(view.offset == 0)
        let wrapped = fields().max { $0.frame.height < $1.frame.height }!
        require(wrapped.frame.height > 40 && wrapped.frame.maxX < TodoWindow.width - 40)
        button("지난날 완료한 일 1개 보기").performClick(nil)
        require(fields().last?.stringValue == "어제 끝낸 일")
        window.rows.scrollToVisible(window.rows.bounds.divided(atDistance: 10, from: .maxYEdge).slice)
        render("todo-window-long.png")
        button("지난날 완료한 일 모두 지우기").performClick(nil)
        require(!store.list.items.contains { $0.title == "어제 끝낸 일" })

        // At midnight today's finished items leave the widget and stay in the window's history.
        let count = view.spots().count
        store.change { $0.items.removeAll { $0.title.hasPrefix("긴 목록") || $0.title.hasPrefix("아주") } }
        refreshDay(Date().addingTimeInterval(86400))
        require(view.spots().count == 6 && count > 6)
        refreshDay()
        require(view.spots().count == 7)
        for size in [Piece.today.minimum, CGSize(width: 184, height: 124), CGSize(width: 420, height: 380)] {
            resize(NSSize(width: size.width + 16, height: size.height + 8))
            require(view.spots().allSatisfy { view.tile.contains($0.rect) })
        }
        resize(size)
        window.panel.performClose(nil)
        store.change { $0 = TodoList() }
        print("PASS to-do shortcuts, scrolling, long titles, history, midnight and sizes")
    }

    private func render(_ name: String, _ shown: NSWindow? = nil) {
        let page = (shown ?? window.panel).contentView!.subviews.first { !($0 is NSVisualEffectView) }!
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(page.bounds.width) * 2,
            pixelsHigh: Int(page.bounds.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = page.bounds.size
        page.cacheDisplay(in: page.bounds, to: rep)
        let image = NSImage(size: page.bounds.size, flipped: false) { r in
            color(0x2b3044).setFill()
            r.fill()
            return rep.draw(
                in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
        }
        let data = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(
            using: .png, properties: [:])
        try! data!.write(to: URL(fileURLWithPath: name))
    }
}

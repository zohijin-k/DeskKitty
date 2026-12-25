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
        require(store.list.items.isEmpty && view.spots().map(\.target) == [.write])
        require(view.acceptsFirstMouse(for: nil))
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
        click(spot(.write)!)
        require(view.composing && !window.panel.isVisible && view.composer.chosen == study)
        view.composer.stop()
        require(!view.composing)
        open(study)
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
            list.edit(old) {
                $0.created = Date().addingTimeInterval(-86400)
                $0.done = $0.created
            }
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

        // At midnight the widget starts a new day with nothing but the plus button.
        let count = view.spots().count
        store.change { $0.items.removeAll { $0.title.hasPrefix("긴 목록") || $0.title.hasPrefix("아주") } }
        refreshDay(Date().addingTimeInterval(86400))
        require(view.spots().map(\.target) == [.write] && count > 4)
        refreshDay()
        require(view.spots().count == 5)
        for size in [Piece.today.minimum, CGSize(width: 184, height: 124), CGSize(width: 420, height: 380)] {
            resize(NSSize(width: size.width + 16, height: size.height + 8))
            require(view.spots().allSatisfy { view.tile.contains($0.rect) })
            let nav = view.navigation()
            require([nav.previous, nav.date, nav.next].allSatisfy { view.tile.contains($0) })
            require(view.spots().allSatisfy { !$0.rect.intersects(nav.date) })
        }
        resize(size)
        checkDays(require, click, button)
        window.panel.performClose(nil)
        store.change { $0 = TodoList() }
        print("PASS to-do shortcuts, scrolling, long titles, history, midnight and sizes")
    }

    /// The arrows, the calendar and what an earlier day allows.
    private func checkDays(
        _ require: (Bool, Int) -> Void, _ click: (NSRect, NSPoint?) -> Void, _ button: (String) -> NSButton
    ) {
        func ok(_ value: Bool, _ line: Int = #line) { require(value, line) }
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: Date())
        func ago(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: today)! }
        window.panel.performClose(nil)
        var late = UUID()
        store.change { list in
            list = sampleTodo()
            late = list.add("도서관 책 반납", to: list.groups[0].id)!
            list.edit(late) {
                $0.created = ago(1).addingTimeInterval(36000)
                $0.done = Date()
            }
            let open = list.add("새 화분 고르기", to: list.groups[1].id)!
            list.edit(open) { $0.created = ago(1).addingTimeInterval(40000) }
            let old = list.add("수영복 챙기기", to: list.groups[2].id)!
            list.edit(old) {
                $0.created = ago(3)
                $0.done = ago(3).addingTimeInterval(3600)
            }
        }
        var pictures = [picture(view)]
        // Today has its own four items and one plus button.
        ok(view.spots().count == 5 && !view.spots().contains { $0.target == .item(late) })
        let composer = view.composer
        let corner = view.spots().last!.rect
        func key(_ selector: Selector) {
            _ = composer.control(composer.field, textView: NSTextView(), doCommandBy: selector)
        }
        let enter = #selector(NSResponder.insertNewline(_:))
        let kept = store.list
        store.change { $0.items.removeAll { $0.created >= today } }
        ok(view.spots().map(\.target) == [.write])
        pictures.insert(picture(view), at: 0)
        // The plus button stays in its corner, opens the text box and enters the text.
        click(corner, nil)
        ok(view.composing && !composer.isHidden && view.spots().last!.rect == corner)
        ok(panel.canBecomeKey && !window.panel.isVisible)
        key(enter)
        ok(view.composing && view.spots().count == 1)
        composer.choose(store.list.groups[1].id)
        key(#selector(NSResponder.insertTab(_:)))
        ok(composer.chosen == store.list.groups[2].id)
        key(#selector(NSResponder.insertTab(_:)))
        ok(composer.chosen == store.list.groups[0].id)
        key(#selector(NSResponder.insertBacktab(_:)))
        pictures.insert(picture(view), at: 1)
        composer.field.stringValue = " 물안경 찾기 "
        key(enter)
        ok(store.list.items.last!.title == "물안경 찾기" && store.list.items.last!.group == composer.chosen)
        ok(view.composing && composer.blank && view.spots().count == 2)
        composer.choose(store.list.groups[0].id)
        composer.field.stringValue = "단어 외우기"
        click(corner, nil)
        ok(store.list.items.last!.group == store.list.groups[0].id && view.composing && composer.blank)
        composer.field.stringValue = "수학 문제 풀기"
        composer.focus()
        pictures.insert(picture(view), at: 2)
        // Esc and a click elsewhere close it and keep the unfinished text.
        key(#selector(NSResponder.cancelOperation(_:)))
        ok(!view.composing && composer.isHidden && !panel.canBecomeKey && !composer.blank)
        click(corner, nil)
        ok(view.composing && composer.field.stringValue == "수학 문제 풀기")
        let editor = composer.field.currentEditor() as! NSTextView
        ok(editor === panel.firstResponder && editor.selectedRange() == NSRange(location: 8, length: 0))
        editor.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
        ok(composer.field.stringValue == "수학 문제 풀기!")
        print("The to-do widget takes the keyboard:", panel.isKeyWindow)
        click(NSRect(x: view.tile.midX, y: view.tile.maxY - 40, width: 1, height: 1), nil)
        ok(!view.composing && !window.panel.isVisible)
        // The last Korean syllable is still being composed when the plus button is clicked.
        composer.field.stringValue = ""
        click(corner, nil)
        let typed = composer.field.currentEditor() as! NSTextView
        typed.insertText("물 주", replacementRange: NSRange(location: NSNotFound, length: 0))
        typed.setMarkedText(
            "기", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
        click(corner, nil)
        ok(store.list.items.last!.title == "물 주기" && composer.blank && !typed.hasMarkedText())
        ok((composer.field.currentEditor() as! NSTextView).string.isEmpty && view.composing)
        click(corner, nil)
        ok(!view.composing)
        composer.field.stringValue = ""
        click(corner, nil)
        click(corner, nil)
        ok(!view.composing)
        // A long list scrolls to the new item. An earlier day has no plus button.
        store.change { $0 = kept }
        click(corner, nil)
        composer.choose(store.list.groups[0].id)
        for i in 1...12 {
            composer.field.stringValue = "이어 적기 \(i)"
            key(enter)
            ok(view.spots().contains { $0.target == .item(store.list.items.last!.id) })
        }
        click(view.navigation().previous, nil)
        ok(!view.composing && view.shown == ago(1) && !view.spots().contains { $0.target == .write })
        show(day: today)
        // Without categories there is only the text box.
        store.change { $0 = TodoList() }
        click(corner, nil)
        composer.field.stringValue = "분류 없는 일"
        key(enter)
        ok(store.list.items.count == 1 && store.list.items[0].group == nil && composer.height == 46)
        key(#selector(NSResponder.cancelOperation(_:)))
        store.change { $0 = kept }
        click(view.navigation().next, nil)
        ok(view.shown == nil)
        let arrow = view.navigation().previous
        click(arrow, nil)
        ok(view.shown == ago(1) && view.navigation().previous == arrow)
        // Two items and no plus buttons.
        ok(view.spots().count == 2 && view.spots().contains { $0.target == .item(late) })
        pictures.append(picture(view))
        click(view.tile, nil)
        ok(window.panel.isVisible && window.day == ago(1))
        ok(window.rows.subviews.compactMap { ($0 as? TitleField)?.stringValue } == ["도서관 책 반납", "새 화분 고르기"])
        render("todo-window-day.png")
        // Moving an item to another day. The window stays on the day it shows.
        let stay = store.list
        func dates() -> [NSButton] {
            window.picker.contentView!.subviews.first!.subviews.compactMap { $0 as? NSButton }
        }
        let old = window.panel.frame
        window.panel.setContentSize(NSSize(width: TodoWindow.width, height: 300))
        func menu(_ title: String) -> NSMenu {
            window.itemMenu(
                store.list.items.first { $0.title == title }!, under: button(title + " 날짜와 분류"))
        }
        func choose(_ title: String, _ name: String) {
            (menu(title).item(withTitle: name) as! Choice).performChoice()
        }
        // Unfinished items also offer the categories. A finished one only offers its day.
        ok(
            menu("새 화분 고르기").items.map(\.title) == [
                "오늘로 옮기기", "날짜 옮기기…", "", "학교 공부", "식물 관찰", "수영", "분류 없음",
            ])
        ok(menu("도서관 책 반납").items.map(\.title) == ["오늘로 옮기기", "날짜 옮기기…"])
        let titles = menu("새 화분 고르기").items.map { ($0.title, $0.state == .on) }
        let shape = NSImage(size: NSSize(width: 170, height: 176), flipped: true) { r in
            var y: CGFloat = 8
            for (title, on) in titles {
                if title.isEmpty {
                    pill(NSRect(x: 12, y: y + 4, width: r.width - 24, height: 1), 0.5, color(0xffffff, 0.25))
                    y += 9
                    continue
                }
                let text: [NSAttributedString.Key: Any] = [
                    .font: NSFont.menuFont(ofSize: 13), .foregroundColor: NSColor.white,
                ]
                if on { ("✓" as NSString).draw(at: NSPoint(x: 10, y: y + 3), withAttributes: text) }
                (title as NSString).draw(at: NSPoint(x: 26, y: y + 3), withAttributes: text)
                y += 25
            }
            return true
        }
        choose("새 화분 고르기", "날짜 옮기기…")
        ok(window.picker.isVisible && window.picker.frame.width == 268)
        let flow = [
            picture(window.rows.enclosingScrollView!.superview!), shape,
            picture(window.picker.contentView!.subviews.first!),
        ]
        dates().first { $0.accessibilityLabel() == "오늘로 옮기기" }!.performClick(nil)
        ok(!window.picker.isVisible && window.day == ago(1) && view.shown == ago(1))
        ok(window.rows.subviews.compactMap { ($0 as? TitleField)?.stringValue } == ["도서관 책 반납"])
        ok(store.list.sections().flatMap(\.items).contains { $0.title == "새 화분 고르기" })
        view.shown = nil
        sheet(flow + [picture(view)], "todo-move.png")
        // The item can go back, also a finished one straight to today.
        show(day: today)
        ok(menu("새 화분 고르기").items.first!.title == "날짜 옮기기…")
        choose("새 화분 고르기", "날짜 옮기기…")
        let back = TodoCard.dayText(ago(1), weekday: false)
        if !calendar.isDate(ago(1), equalTo: today, toGranularity: .month) { window.picker.move(-1) }
        dates().first { $0.accessibilityLabel()!.hasPrefix(back) }!.performClick(nil)
        show(day: ago(1))
        ok(window.rows.subviews.filter { $0 is TitleField }.count == 2)
        choose("도서관 책 반납", "오늘로 옮기기")
        ok(store.list.items.first { $0.id == late }!.done != nil)
        ok(store.list.sections().flatMap(\.items).contains { $0.id == late })
        store.change { $0 = stay }
        choose("도서관 책 반납", "날짜 옮기기…")
        window.picker.cancelOperation(nil)
        ok(window.rows.subviews.contains { ($0 as? TitleField)?.stringValue == "도서관 책 반납" })
        choose("도서관 책 반납", "날짜 옮기기…")
        window.panel.performClose(nil)
        ok(!window.picker.isVisible)
        store.change { $0 = stay }
        window.panel.setFrame(old, display: false)
        click(view.tile, nil)
        ok(window.panel.isVisible && window.day == ago(1))
        // A new item belongs to today, so both lists return to it.
        window.input.stringValue = "오늘 새로 적은 일"
        window.input.sendAction(window.input.action, to: window.input.target)
        ok(view.shown == nil && window.day == nil && store.list.items.last!.title == "오늘 새로 적은 일")
        window.panel.performClose(nil)

        click(view.navigation().date, nil)
        ok(picker.isVisible)
        pictures.append(picture(picker.contentView!.subviews.first!))
        click(view.navigation().date, nil)
        ok(!picker.isVisible)
        click(view.navigation().date, nil)
        picker.cancelOperation(nil)
        ok(!picker.isVisible)
        func days() -> [NSButton] {
            picker.contentView!.subviews.first!.subviews.compactMap { $0 as? NSButton }
                .filter { $0.accessibilityLabel()!.contains("일") }
        }
        func press(_ day: Date) {
            click(view.navigation().date, nil)
            if !calendar.isDate(day, equalTo: view.shown ?? today, toGranularity: .month) { picker.move(-1) }
            let name = TodoCard.dayText(day, weekday: false)
            days().first { ($0.accessibilityLabel()! + ",").hasPrefix(name + ",") }!.performClick(nil)
        }
        press(ago(3))
        ok(view.shown == ago(3) && !picker.isVisible && view.spots().count == 1)
        click(view.navigation().previous, nil)
        ok(view.shown == ago(4) && view.spots().isEmpty)
        pictures.append(picture(view))
        click(view.navigation().date, nil)
        let marked = days().filter { $0.accessibilityLabel()!.contains("적은 일 있음") }.count
        let month = [ago(0), ago(1), ago(3)].filter {
            calendar.isDate($0, equalTo: ago(4), toGranularity: .month)
        }
        ok(marked == month.count)
        picker.cancelOperation(nil)
        // Checking from an earlier day finishes the item now, and midnight returns to today.
        show(day: ago(1))
        click(view.spots()[1].rect, nil)
        ok(store.list.open == 4)
        refreshDay(Date().addingTimeInterval(86400))
        ok(view.shown == nil)
        refreshDay()
        ok(view.shown == nil && !view.composing)
        sheet(pictures, "todo-days.png")
        sheet(Array(pictures.prefix(4)), "todo-write.png")
        print("PASS to-do arrows, calendar, earlier days and return to today")
    }

    private func picture(_ view: NSView) -> NSImage {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2,
            pixelsHigh: Int(view.bounds.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(rep)
        return image
    }

    /// The pictures side by side on a plain backdrop, at twice the size.
    private func sheet(_ pictures: [NSImage], _ name: String) {
        let width = pictures.reduce(24) { $0 + $1.size.width + 24 }
        let height = pictures.map(\.size.height).max()! + 48
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(width) * 2, pixelsHigh: Int(height) * 2, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)!
        rep.size = NSSize(width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color(0x55607c).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        var x: CGFloat = 24
        for image in pictures {
            let box = NSRect(
                x: x, y: height - 24 - image.size.height, width: image.size.width, height: image.size.height)
            pill(image.size.width != 256 ? box : box.insetBy(dx: 8, dy: 4), 17, color(0x2b3044, 0.85))
            image.draw(in: box)
            x += image.size.width + 24
        }
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: name))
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

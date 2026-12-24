import Cocoa

/// Offscreen fixtures only. Never enumerate windows or render an existing desktop view.
enum WidgetExamples {
    static func render() throws {
        precondition(testing && Profile.city == nil && Profile.login.isEmpty)
        let calendar = TileContent(1)
        calendar.day = Calendar(identifier: .gregorian).date(
            from: DateComponents(year: 2025, month: 4, day: 16, hour: 12))!
        try scene("smart-layout", height: 348, colors: [0x182c47, 0x387272, 0x9bb79b]) {
            let before: Geometry = [
                .clock: R(x: 36, y: 161, width: 248, height: 128),
                .calendar: R(x: 36, y: 77, width: 348, height: 68),
            ]
            let target = R(x: 36, y: 109, width: 348, height: 180)
            let after = SmartLayout.push(
                .clock, to: target, base: before, area: R(x: 0, y: 0, width: 824, height: 348))!
            precondition(after[.calendar]?.maxY == target.minY - 16)
            for (example, dx, title) in [(before, 0.0, "크기 변경 전"), (after, 404.0, "시계를 키운 후")] {
                caption(title, x: 36 + dx, y: 317, size: 15, weight: .semibold)
                clock(example[.clock]!.offsetBy(dx: dx, dy: 0))
                tile(calendar, in: example[.calendar]!.offsetBy(dx: dx, dy: 0))
            }
            divider(348)
        }

        let reminders = TileContent(2)
        reminders.lines = [
            "도서관에 책 반납하기", "작은 화분에 물 주기", "자전거 타이어 점검", "전시회 입장권 예매",
            "새 원두 주문하기", "산책 코스 찾아보기", "주말 요리 재료 준비", "필름 현상 맡기기", "드로잉 수업 신청",
            "여행 사진 정리하기", "빵 반죽 냉장 보관", "읽고 싶은 책 목록 만들기",
        ]
        reminders.count = reminders.lines.count
        try scene("reminders", height: 348, colors: [0x232944, 0x5b567f, 0xbc8882]) {
            caption("높이 130pt  ·  5개", x: 36, y: 317, size: 15)
            caption("높이 268pt  ·  12개", x: 440, y: 317, size: 15)
            tile(reminders, in: R(x: 36, y: 159, width: 348, height: 130))
            tile(reminders, in: R(x: 440, y: 21, width: 348, height: 268))
            divider(348)
        }

        // The shelf reads its model synchronously. Only these literal names are drawn.
        let original = entries
        defer { entries = original }
        entries = ["여행 사진", "드로잉", "독서 노트", "레시피", "보관함"].map {
            ShelfEntry(url: URL(fileURLWithPath: "/example").appendingPathComponent($0))
        }
        try scene("folders", height: 164, colors: [0x18364d, 0x4d7085, 0x9991b1]) {
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.translateBy(x: 36, y: 34)
            glass(R(x: 0, y: 0, width: 752, height: 96), radius: 22)
            stripPanel(752)
            ctx.restoreGState()
        }
        try gallery(calendar: calendar, reminders: reminders)
    }

    private static func scene(
        _ name: String, width: CGFloat = 824, height: CGFloat, colors: [Int], draw: () -> Void
    ) throws {
        let area = R(x: 0, y: 0, width: width, height: height)
        let image = bitmap(area.size) {
            NSGradient(colors: colors.map { color($0) })!.draw(in: area, angle: 28)
            draw()
        }
        let data = NSBitmapImageRep(cgImage: image).representation(
            using: .jpeg, properties: [.compressionFactor: 0.93])!
        try data.write(to: URL(fileURLWithPath: name + ".jpg"))
    }

    private static func divider(_ height: CGFloat) {
        pill(R(x: 411.5, y: 24, width: 1, height: height - 48), 0.5, color(0xffffff, 0.21))
    }

    private static func glass(_ r: R, radius: CGFloat) {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 16, color: color(0x0e1b2e, 0.25).cgColor)
        pill(r, radius, color(0x0e1d35, 0.58), color(0xffffff, 0.2), 0.8)
        ctx.restoreGState()
    }

    private static func tile(_ view: TileContent, in rect: R) {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        view.frame.size = rect.insetBy(dx: -8, dy: -4).size
        ctx.translateBy(x: rect.minX - 8, y: rect.minY - 4)
        glass(view.tileRect, radius: 17)
        view.draw(view.bounds)
        ctx.restoreGState()
    }

    private static func clock(_ frame: R) {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        ctx.translateBy(x: frame.minX, y: frame.minY)
        ctx.scaleBy(x: frame.width / 418, y: frame.height / 216)
        for (i, value) in ["09", "41"].enumerated() {
            let x = CGFloat(i) * 218
            glass(R(x: x, y: 0, width: 200, height: 216), radius: 25)
            for top in [true, false] {
                ctx.draw(face(value, top: top), in: R(x: x, y: top ? 108 : 0, width: 200, height: 108))
            }
        }
        ctx.restoreGState()
    }
}

extension WidgetExamples {
    private static func gallery(calendar: TileContent, reminders: TileContent) throws {
        precondition(testing && prefs.object(forKey: "dockApps") == nil)
        prefs.set("서울", forKey: "weatherCity")
        prefs.set(["/Applications/Safari.app", "/System/Applications/Notes.app"], forKey: "dockApps")
        defer {
            prefs.removeObject(forKey: "weatherCity")
            prefs.removeObject(forKey: "dockApps")
        }
        try FileManager.default.createDirectory(atPath: "widgets", withIntermediateDirectories: true)
        func center(_ w: CGFloat, _ h: CGFloat) -> R {
            R(x: (360 - w) / 2, y: (216 - h) / 2, width: w, height: h)
        }
        var cards: [(String, String)] = []
        func card(_ name: String, _ label: String, _ colors: [Int], _ draw: () -> Void) throws {
            cards.append((name, label))
            try scene("widgets/" + name, width: 360, height: 216, colors: colors, draw: draw)
        }
        let sea = [0x162f49, 0x387272, 0x9bb79b]
        let sky = [0x203650, 0x4d7085, 0xa19bc2]
        let dusk = [0x232944, 0x5b567f, 0xbc8882]
        try card("clock", "플립 시계", sea) { clock(center(312, 162)) }
        try card("calendar", "달력", sky) { tile(calendar, in: center(324, 90)) }
        let weather = TileContent(0)
        weather.weather = Conditions(
            current: .init(temperature: 21, code: 1, isDay: 1),
            daily: .init(highs: [24], lows: [14]))
        try card("weather", "날씨", dusk) { tile(weather, in: center(260, 130)) }
        reminders.lines = Array(reminders.lines.prefix(6))
        reminders.count = reminders.lines.count
        try card("reminders", "미리 알림", dusk) { tile(reminders, in: center(284, 162)) }
        try card("github", "GitHub 잔디", sea) { tile(sampleActivity(), in: center(320, 138)) }
        try card("monitor", "시스템 모니터", sky) { tile(sampleMonitor(), in: center(306, 144)) }
        entries = Array(entries.prefix(3))
        try card("folders", "폴더 보관함", sky) {
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.translateBy(x: 20, y: 60)
            glass(R(x: 0, y: 0, width: 320, height: 96), radius: 22)
            stripPanel(320)
        }
        let console = center(328, 176)
        let contents = DeskConsole.exampleImage(size: console.size)
        try card("terminal", "터미널", dusk) {
            glass(console, radius: 17)
            NSGraphicsContext.current!.cgContext.draw(contents, in: console)
        }
        try card("focus", "포모도로", sky) { focus(in: center(312, 99)) }
        try card("todo", "To do list", dusk) { todo(in: center(240, 198)) }
        let dock = SideDock()
        try card("dock", "보조 Dock", sea) {
            clock(R(x: 101, y: 48, width: 232, height: 120))
            let ctx = NSGraphicsContext.current!.cgContext
            let scale = 196 / dock.height
            ctx.translateBy(x: 12, y: 10)
            ctx.scaleBy(x: scale, y: scale)
            glass(R(x: 0, y: 0, width: 68, height: dock.height), radius: 23)
            pill(R(x: 11, y: 65, width: 46, height: 1), 0.5, color(0xffffff, 0.24))
            // Use the stock Downloads artwork even if the local folder has a custom icon.
            let stock =
                "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/DownloadsFolder.icns"
            for (index, button) in dock.buttons.enumerated() {
                let icon = index == dock.buttons.count - 1 ? NSImage(contentsOfFile: stock) : button.image
                icon?.draw(in: dock.frame(index, false))
            }
        }
        try contactSheet(cards)
    }

    private static func focus(in rect: R) {
        let view = FocusView()
        view.frame.size = rect.insetBy(dx: -8, dy: -4).size
        view.layoutSubtreeIfNeeded()
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.translateBy(x: rect.minX - 8, y: rect.minY - 4)
        glass(view.tile, radius: 17)
        view.draw(view.bounds)
        for button in view.subviews {
            ctx.saveGState()
            ctx.translateBy(x: button.frame.minX, y: button.frame.minY)
            button.draw(button.bounds)
            ctx.restoreGState()
        }
    }

    private static func todo(in rect: R) {
        let view = TodoCard()
        view.frame.size = rect.insetBy(dx: -8, dy: -4).size
        view.day = Calendar(identifier: .gregorian).date(
            from: DateComponents(year: 2025, month: 4, day: 16, hour: 12))!
        view.list = sampleTodo()
        view.list.removeGroup(view.list.groups[2].id)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.translateBy(x: rect.minX - 8, y: rect.minY - 4)
        glass(view.tile, radius: 17)
        view.draw(view.bounds)
    }

    private static func contactSheet(_ cards: [(String, String)]) throws {
        precondition(cards.count == 11)
        let size = NSSize(width: 1152, height: 1120)
        let images = try cards.map { name, title in
            let data = try Data(contentsOf: URL(fileURLWithPath: "widgets/" + name + ".jpg"))
            return (NSBitmapImageRep(data: data)!.cgImage!, title)
        }
        let image = bitmap(size) {
            let ctx = NSGraphicsContext.current!.cgContext
            color(0x121923).setFill()
            R(origin: .zero, size: size).fill()
            for (i, card) in images.enumerated() {
                // Two pictures are centered under the first nine.
                let x = 24 + (i < 9 ? CGFloat(i % 3) : CGFloat(i) - 8.5) * 372
                let y = CGFloat(880 - (i / 3) * 274)
                let rect = R(x: x, y: y, width: 360, height: 216)
                ctx.saveGState()
                NSBezierPath(roundedRect: rect, xRadius: 13, yRadius: 13).addClip()
                ctx.draw(card.0, in: rect)
                ctx.restoreGState()
                let title = NSAttributedString(
                    string: card.1,
                    attributes: [
                        .foregroundColor: NSColor.white,
                        .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
                    ])
                title.draw(at: NSPoint(x: rect.midX - title.size().width / 2, y: y - 34))
            }
        }
        let data = NSBitmapImageRep(cgImage: image).representation(
            using: .jpeg, properties: [.compressionFactor: 0.9])!
        try data.write(to: URL(fileURLWithPath: "widget-gallery.jpg"))
    }
}

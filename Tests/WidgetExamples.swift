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
    }

    private static func scene(_ name: String, height: CGFloat, colors: [Int], draw: () -> Void) throws {
        let area = R(x: 0, y: 0, width: 824, height: height)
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

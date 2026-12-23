import Cocoa

extension SmartLayout {
    static func check() {
        let area = CGRect(x: 0, y: 85, width: 1920, height: 965)
        let base: Geometry = [
            .clock: CGRect(x: 32, y: 726, width: 580, height: 300),
            .calendar: CGRect(x: 30, y: 650, width: 305, height: 60),
            .weather: CGRect(x: 357, y: 650, width: 141, height: 62),
            .reminders: CGRect(x: 31, y: 506, width: 288, height: 130),
        ]
        let start = base[.clock]!
        let large = CGRect(x: 32, y: 626, width: 774, height: 400)
        let pushed = push(.clock, to: large, base: base, area: area)!
        for key in [Piece.calendar, .weather, .reminders] {
            precondition(pushed[key] == base[key]!.offsetBy(dx: 0, dy: -100))
        }
        var memory = PushHistory()
        memory.record(.clock, base: base, result: pushed)
        let recovered = try! JSONDecoder().decode(PushHistory.self, from: JSONEncoder().encode(memory))
        precondition(recovered.resting(.clock, in: pushed) == base)
        precondition(
            push(.clock, to: start, base: recovered.resting(.clock, in: pushed), area: area) == base)
        let huge = CGRect(x: 32, y: 120, width: 1753, height: 906)
        let limited = fit(
            .clock, from: start, to: huge, base: base, area: area,
            bound: { r in
                DisplayLayout.bounded(.clock, r, within: area, shelf: .zero, horizontal: false)
            })!
        precondition(limited[.clock]!.height > large.height && limited[.clock]!.height < huge.height)
        precondition(limited[.reminders]!.minY >= area.minY + 8)
        precondition(
            snap(
                start.offsetBy(dx: 3, dy: 0), against: [CGRect(x: 32, y: 650, width: 305, height: 60)],
                corner: nil, proportional: false) == start)
        print("PASS clock cascade, exact reversal, saved history, snapping and Dock boundary")
    }
}

extension ScreenProfiles {
    static func checkLayouts() {
        let left = WidgetDisplay(
            id: "A", frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), builtIn: false)
        let right = WidgetDisplay(
            id: "B", frame: CGRect(x: 1920, y: -80, width: 1920, height: 1080), builtIn: false)
        let laptop = WidgetDisplay(
            id: "internal", frame: CGRect(x: 0, y: 0, width: 1440, height: 900), builtIn: true)
        let small = WidgetDisplay(
            id: "B", frame: CGRect(x: -1280, y: 60, width: 1280, height: 800), builtIn: false)
        var store = ScreenProfiles()
        let solo: [Piece: CGRect] = [.clock: CGRect(x: 32, y: 655, width: 478, height: 247)]
        let both: [Piece: CGRect] = [
            .clock: CGRect(x: 32, y: 779, width: 478, height: 247),
            .terminal: CGRect(x: 1952, y: 657, width: 371, height: 289),
        ]
        store.save(solo, on: [laptop])
        store.save(both, on: [left, right])
        let data = try! JSONEncoder().encode(store)
        var recovered = try! JSONDecoder().decode(Self.self, from: data)
        precondition(recovered.resolve([laptop]) == solo)
        precondition(recovered.resolve([right, left]) == both)
        precondition(recovered.resolve([left, right, laptop]) == both)
        precondition(
            recovered.resolve([small, left])?[.terminal]
                == CGRect(x: -1248, y: 517, width: 371, height: 289))
        precondition(recovered.resolve([left]) == nil)
        recovered.save([:], on: [laptop])
        precondition(recovered.resolve([laptop])?.isEmpty == true)
        precondition(recovered.resolve([left, right]) == both)
        print(
            "PASS display identity, local offsets, resolution changes, laptop, reconnect and independent reset"
        )
    }
}

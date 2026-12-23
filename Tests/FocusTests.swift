import Foundation

extension FocusSession {
    static func check() {
        let t = Date(timeIntervalSinceReferenceDate: 0)
        func at(_ seconds: Double) -> Date { t.addingTimeInterval(seconds) }
        var s = FocusSession()
        precondition(s.clock == "25:00" && s.label == "Focus" && s.action == "시작")
        s.toggle(t)
        s.advance(at(60.4))
        precondition(s.clock == "24:00" && s.action == "일시 정지")
        s.toggle(at(61))
        s.advance(at(900))
        precondition(s.clock == "23:59" && s.action == "계속")
        s.toggle(at(900))
        s.advance(at(900 + 1439))
        precondition(s.label == "Break" && s.running && s.clock == "05:00" && s.round == 1)
        s.advance(at(900 + 1439 + 300))
        precondition(s.label == "Focus" && !s.running && s.round == 2 && s.clock == "25:00")
        s.toggle(t)
        s.advance(at(1600))
        precondition(s.label == "Break" && s.clock == "03:20")
        s.restart()
        precondition(s.clock == "05:00" && !s.running)
        // Waking long after both deadlines stops at the next focus period.
        s = FocusSession()
        s.toggle(t)
        s.advance(at(40000))
        precondition(s.label == "Focus" && s.round == 2 && !s.running)
        s = FocusSession()
        for _ in 0..<7 { s.skip(t) }
        precondition(s.label == "Long Break" && s.clock == "15:00" && s.round == 4 && !s.running)
        s.skip(t)
        precondition(s.label == "Focus" && s.round == 1)
        s.toggle(t)
        s.skip(at(5))
        precondition(s.label == "Break" && s.running && s.clock == "05:00")
        s.skip(at(6))
        precondition(s.label == "Focus" && !s.running)
        print("PASS focus periods, pause, automatic break, wake, skip and long break")
    }
}

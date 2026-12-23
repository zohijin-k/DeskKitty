import Cocoa

extension ReminderList {
    static func check() {
        guard testing else { return }
        precondition(prefs.integer(forKey: "reminderDisplay") == 0)
        precondition(
            titleLimit(mode: 0, screenHeight: 1080) == 0 && titleLimit(mode: 1, screenHeight: 1080) == 0)
        for mode in 2...5 { precondition(titleLimit(mode: mode, screenHeight: 1080) == mode) }
        let titles = (1...60).map {
            "\($0). "
                + ["집 앞 산책하기", "회의 자료 정리", "책 반납", "친구와 저녁 약속", "다음 주 일정 확인하기", "장보기 목록 작성"][$0 % 6]
        }
        let long = String(repeating: "다음 주까지 준비할 내용과 일정 정리하기 ", count: 4)
        let sample = [long] + titles.dropFirst()
        let compact = CGRect(x: 8, y: 4, width: 348, height: 130)
        let large = CGRect(x: 8, y: 4, width: 348, height: 268)
        precondition(rows(sample, in: compact).count == 5)
        precondition(rows(sample, in: large).count == 12)
        precondition(rows(sample, in: large).first?.wraps == false)
        precondition(rows(Array(sample.prefix(5)), in: large).first?.wraps == true)
        precondition(rows([], in: large).isEmpty)
        for h in 121...1080 {
            let r = CGRect(x: 8, y: 4, width: 146, height: h)
            let list = rows(sample, in: r)
            precondition(
                list.count == min(sample.count, titleLimit(mode: automatic, screenHeight: CGFloat(h))))
            precondition(list.allSatisfy { r.contains($0.rect) && r.contains($0.marker) })
            precondition(zip(list, list.dropFirst()).allSatisfy { $0.rect.minY >= $1.rect.maxY })
        }
        print("PASS reminder limits, 960 heights, spare-line wrapping, 5 and 12 rows")
    }
}

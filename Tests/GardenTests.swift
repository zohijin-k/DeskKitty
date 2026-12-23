import Foundation

/// Use synthetic markup so the test has no network dependency or profile data.
func testGarden() {
    let calendar = Calendar(identifier: .gregorian)
    let start = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1))!
    let html = (0..<365).map { offset -> String in
        let date = calendar.date(byAdding: .day, value: offset, to: start)!
        let key = String(
            format: "%04d-%02d-%02d", calendar.component(.year, from: date),
            calendar.component(.month, from: date), calendar.component(.day, from: date))
        let count = offset == 0 ? "No" : "1,234"
        return
            #"<td data-date="\#(key)" id="d\#(offset)" data-level="2"></td><tool-tip for="d\#(offset)">\#(count) contributions</tool-tip>"#
    }.joined()
    guard let garden = Garden.parse(html), garden.days.count == 365,
        garden.days["2024-01-01"]?.count == 0, garden.days["2024-01-02"]?.count == 1234,
        Garden.parse("Unavailable") == nil
    else { fatalError("Contribution graph parsing failed") }
    print("PASS contribution graph, counts and malformed responses")
}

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
    let reordered = html.replacingOccurrences(
        of: #"<td data-date=""#, with: #"<div data-level='3' data-date=""#
    )
    .replacingOccurrences(of: #" data-level="2"></td>"#, with: #"></div>"#)
    .replacingOccurrences(of: "1,234 contributions", with: "<b>1</b>&nbsp;contribution")
    let variant = Garden.parse(reordered)
    precondition(variant?.days["2024-02-29"]?.count == 1)
    precondition(variant?.days["2024-02-29"]?.level == 3)
    let direct = reordered.replacingOccurrences(of: "data-level='3'", with: "data-count=17 data-level='4'")
    precondition(Garden.parse(direct)?.days["2024-01-01"]?.count == 17)
    let unknown = html.replacingOccurrences(of: "tool-tip", with: "other")
    precondition(Garden.parse(unknown)?.days["2024-01-02"]?.count == nil)
    precondition(Garden.parse(html.replacingOccurrences(of: "2024-02-29", with: "2024-02-30")) == nil)
    precondition(Garden.parse(html + html) == nil)
    precondition(Garden.parse(String(html.prefix(html.count / 2))) == nil)
    precondition(Garden.parse(String(repeating: " ", count: 4_000_001)) == nil)
    print("PASS graph variants, changed markup, counts, duplicate, invalid and truncated responses")
}

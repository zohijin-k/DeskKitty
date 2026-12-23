import Foundation

struct Garden: Codable {
    struct Cell: Codable { let level: Int, count: Int? }
    var days = [String: Cell]()
    var fetched = Date()

    /// GitHub renders a public HTML fragment. Neither attribute order nor tooltip
    /// markup is stable. Prefer explicit counts and never turn missing data into zero.
    static func parse(_ html: String) -> Self? {
        guard html.utf8.count <= 4_000_000 else { return nil }
        let tags = try? NSRegularExpression(
            pattern: #"<(td|tool-tip|div|span)\b([^<>]{0,4096})>"#, options: .caseInsensitive)
        let attributes = try? NSRegularExpression(
            pattern: #"([a-zA-Z0-9_:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>]+))"#)
        let countText = try? NSRegularExpression(
            pattern: #"^\s*(no|[0-9]{1,9}|[0-9]{1,3}(?:,[0-9]{3}){1,2})\s+contributions?\b"#,
            options: .caseInsensitive)
        guard let tags, let attributes, let countText else { return nil }
        let source = html as NSString
        var numbers = [String: Int]()
        var cells = [String: (Int, String, Int?)]()
        var valid = true
        let calendar = Calendar(identifier: .gregorian)
        func isDate(_ value: String) -> Bool {
            let parts = value.split(separator: "-")
            guard value.utf8.count == 10, parts.map(\.count) == [4, 2, 2],
                value.utf8.allSatisfy({ $0 == 45 || (48...57).contains($0) }),
                let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
            else { return false }
            return DateComponents(year: year, month: month, day: day).isValidDate(in: calendar)
        }
        tags.enumerateMatches(in: html, range: NSRange(location: 0, length: source.length)) {
            match, _, stop in
            guard let match else { return }
            var values = [String: String]()
            attributes.enumerateMatches(in: html, range: match.range(at: 2)) { attr, _, _ in
                guard let attr else { return }
                let key = source.substring(with: attr.range(at: 1)).lowercased()
                for i in 2...4 where attr.range(at: i).location != NSNotFound {
                    values[key] = source.substring(with: attr.range(at: i))
                }
            }
            if source.substring(with: match.range(at: 1)).lowercased() == "tool-tip", let id = values["for"] {
                let start = NSMaxRange(match.range)
                let range = NSRange(location: start, length: min(512, source.length - start))
                let end = source.range(of: "</tool-tip", options: .caseInsensitive, range: range)
                guard end.location != NSNotFound else { return }
                let text = source.substring(with: NSRange(location: start, length: end.location - start))
                    .replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "&nbsp;", with: " ")
                if let number = countText.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) {
                    let token = (text as NSString).substring(with: number.range(at: 1))
                    numbers[id] =
                        token.lowercased() == "no" ? 0 : Int(token.replacingOccurrences(of: ",", with: ""))
                }
                return
            }
            guard let date = values["data-date"], let raw = values["data-level"] else { return }
            guard isDate(date), let level = Int(raw), (0...4).contains(level), cells[date] == nil else {
                valid = false
                stop.pointee = true
                return
            }
            let direct = values["data-count"].flatMap(Int.init).flatMap { $0 >= 0 ? $0 : nil }
            cells[date] = (level, values["id"] ?? "", direct)
        }
        guard valid, (365...378).contains(cells.count) else { return nil }
        var garden = Garden()
        for (date, cell) in cells {
            garden.days[date] = Cell(level: cell.0, count: cell.2 ?? numbers[cell.1])
        }
        return garden
    }
}

import Foundation

struct TodoItem: Codable, Equatable {
    var id = UUID()
    var title: String
    var created = Date()
    var done: Date?
    /// The category. Nil, or the ID of a deleted category, means none.
    var group: UUID?
}

struct TodoGroup: Codable, Equatable {
    var id = UUID()
    var name: String
    var color: Int
}

/// Items by category. Each one belongs to the day it was written.
struct TodoList: Codable, Equatable {
    static let palette = [
        ("분홍", 0xffb3c7), ("초록", 0xb5dba0), ("파랑", 0x9bcbff), ("보라", 0xc9b3ff), ("노랑", 0xffdf92),
        ("주황", 0xffbf9b), ("민트", 0xa9ecdd),
    ]
    static let nameLength = 20
    static let titleLength = 300

    struct Section {
        let group: TodoGroup?
        let items: [TodoItem]
    }

    var items = [TodoItem]()
    var groups = [TodoGroup]()

    var open: Int { items.filter { $0.done == nil }.count }
    func group(_ id: UUID?) -> TodoGroup? { groups.first { $0.id == id } }

    func sections(_ now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> [Section] {
        let start = calendar.startOfDay(for: now)
        let current = items.filter { $0.created >= start }
        let loose = current.filter { group($0.group) == nil }
        return groups.map { group in Section(group: group, items: current.filter { $0.group == group.id }) }
            + (loose.isEmpty ? [] : [Section(group: nil, items: loose)])
    }

    /// Today's list, or for an earlier day what was written on that day.
    func sections(on day: Date, now: Date, calendar: Calendar = .autoupdatingCurrent) -> [Section] {
        if calendar.isDate(day, inSameDayAs: now) { return sections(now, calendar: calendar) }
        let written = items.filter { calendar.isDate($0.created, inSameDayAs: day) }
        let loose = written.filter { group($0.group) == nil }
        let sections =
            groups.map { group in Section(group: group, items: written.filter { $0.group == group.id }) }
            + [Section(group: nil, items: loose)]
        return sections.filter { !$0.items.isEmpty }
    }

    /// The start of every day on which an item was written.
    func days(calendar: Calendar = .autoupdatingCurrent) -> Set<Date> {
        Set(items.map { calendar.startOfDay(for: $0.created) })
    }

    /// Finished on an earlier day, newest first.
    func past(_ now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> [TodoItem] {
        let start = calendar.startOfDay(for: now)
        return items.filter { $0.done.map { $0 < start } ?? false }.sorted { $0.done! > $1.done! }
    }

    static func clean(_ text: String, limit: Int = titleLength) -> String {
        let line = text.components(separatedBy: .newlines).joined(separator: " ")
        let short = line.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit)
        return short.trimmingCharacters(in: .whitespaces)
    }

    @discardableResult
    mutating func add(_ title: String, to group: UUID? = nil) -> UUID? {
        let text = Self.clean(title)
        guard !text.isEmpty else { return nil }
        let item = TodoItem(title: text, group: self.group(group)?.id)
        items.append(item)
        return item.id
    }

    mutating func edit(_ id: UUID, _ change: (inout TodoItem) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[i])
    }

    mutating func toggle(_ id: UUID, now: Date = Date()) {
        edit(id) { $0.done = $0.done == nil ? now : nil }
    }

    /// Puts an item on today or an earlier day. The day it was finished does not change.
    mutating func move(
        _ id: UUID, to day: Date, now: Date = Date(), calendar: Calendar = .autoupdatingCurrent
    ) {
        let start = calendar.startOfDay(for: day)
        guard start <= now else { return }
        edit(id) {
            guard !calendar.isDate($0.created, inSameDayAs: day) else { return }
            $0.created = calendar.isDate(day, inSameDayAs: now) ? now : start
        }
    }

    /// Nil when the name can be used. Pass the ID of a category that is being renamed.
    func problem(with name: String, for id: UUID? = nil) -> String? {
        let text = Self.clean(name, limit: Self.nameLength)
        if text.isEmpty { return "분류 이름을 입력해 주세요." }
        return groups.contains { $0.name == text && $0.id != id } ? "같은 이름의 분류가 있습니다." : nil
    }

    /// The first of the least used colors.
    var nextColor: Int {
        let uses = Self.palette.map { entry in groups.filter { $0.color == entry.1 }.count }
        return Self.palette[uses.firstIndex(of: uses.min()!)!].1
    }

    @discardableResult
    mutating func addGroup(_ name: String, color: Int? = nil) -> UUID? {
        guard problem(with: name) == nil else { return nil }
        let group = TodoGroup(name: Self.clean(name, limit: Self.nameLength), color: color ?? nextColor)
        groups.append(group)
        return group.id
    }

    mutating func editGroup(_ id: UUID, _ change: (inout TodoGroup) -> Void) {
        guard let i = groups.firstIndex(where: { $0.id == id }) else { return }
        change(&groups[i])
    }

    /// The items stay in the list without a category.
    mutating func removeGroup(_ id: UUID) {
        for i in items.indices where items[i].group == id { items[i].group = nil }
        groups.removeAll { $0.id == id }
    }

    mutating func moveGroup(_ id: UUID, by step: Int) {
        guard let from = groups.firstIndex(where: { $0.id == id }) else { return }
        let to = min(max(0, from + step), groups.count - 1)
        groups.insert(groups.remove(at: from), at: to)
    }
}

/// One local JSON file. Every change is written at once.
final class TodoStore {
    private let file: URL?
    private(set) var list = TodoList()
    /// The last change is not on disk yet.
    private(set) var failed = false
    /// An unreadable file is still in place, so nothing may replace it.
    private(set) var locked = false
    var changed: () -> Void = {}

    init(file: URL?) {
        self.file = file
        guard let file, FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            list = try JSONDecoder().decode(TodoList.self, from: Data(contentsOf: file))
        } catch {
            // Keep the unreadable file for recovery and start a new one.
            let name =
                "\(file.deletingPathExtension().lastPathComponent)-읽지 못함-\(UUID().uuidString.prefix(8)).json"
            let copy = file.deletingLastPathComponent().appendingPathComponent(name)
            locked = (try? FileManager.default.moveItem(at: file, to: copy)) == nil
            failed = locked
        }
    }

    func change(_ edit: (inout TodoList) -> Void) {
        let old = list
        edit(&list)
        guard list != old || failed else { return }
        save()
        changed()
    }

    private func save() {
        guard let file, !locked else { return }
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(list).write(to: file, options: .atomic)
            failed = false
        } catch {
            failed = true
        }
    }
}

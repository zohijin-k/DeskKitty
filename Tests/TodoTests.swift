import Foundation

func testTodoList() throws {
    var seoul = Calendar(identifier: .gregorian)
    seoul.timeZone = TimeZone(identifier: "Asia/Seoul")!
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        seoul.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    func titles(_ list: TodoList, _ now: Date) -> [[String]] {
        list.sections(now, calendar: seoul).map { $0.items.map(\.title) }
    }

    var list = TodoList()
    precondition(list.sections().isEmpty && list.add("  \n ") == nil)
    let study = list.addGroup(" 학교 공부 ")!
    let plants = list.addGroup("식물 관찰")!
    precondition(list.addGroup("학교 공부") == nil && list.addGroup("  ") == nil)
    precondition(list.problem(with: "학교 공부", for: study) == nil)
    precondition(list.problem(with: "학교 공부", for: plants) != nil)
    precondition(list.groups.map(\.name) == ["학교 공부", "식물 관찰"])
    for i in 0..<6 { list.addGroup("분류 \(i)") }
    precondition(Set(list.groups.prefix(7).map(\.color)).count == 7)
    precondition(list.groups[7].color == list.groups[0].color)
    for group in list.groups.dropFirst(2) { list.removeGroup(group.id) }
    let long = list.addGroup(String(repeating: "가", count: 40))!
    precondition(list.group(long)?.name.count == TodoList.nameLength)
    list.removeGroup(long)

    let book = list.add("책\n읽기", to: study)!
    list.add("발표 자료", to: study)
    let moss = list.add("이끼 사진", to: plants)!
    list.add("도서관 가기")
    for id in list.items.map(\.id) { list.edit(id) { $0.created = at(24, 9) } }
    list.toggle(book, now: at(24, 23, 59))
    precondition(titles(list, at(24, 23, 59)) == [["책 읽기", "발표 자료"], ["이끼 사진"], ["도서관 가기"]])
    precondition(list.open == 3 && list.past(at(24, 23, 59), calendar: seoul).isEmpty)
    // A new day starts empty. Everything stays on the day it was written.
    precondition(titles(list, at(25, 0)) == [[], []])
    precondition(list.past(at(25, 0), calendar: seoul).map(\.id) == [book])
    list.toggle(book, now: at(25, 9))
    precondition(titles(list, at(25, 9)) == [[], []] && list.open == 4)
    list.moveGroup(plants, by: -1)
    list.moveGroup(plants, by: -1)
    precondition(list.groups.map(\.id) == [plants, study])
    list.removeGroup(plants)
    precondition(list.items.first { $0.id == moss }?.group == nil && list.items.count == 4)
    precondition(titles(list, at(24, 12)) == [["책 읽기", "발표 자료"], ["이끼 사진", "도서관 가기"]])
    precondition(TodoList.clean(String(repeating: "a", count: 900)).count == TodoList.titleLength)
    print("PASS to-do categories, midnight, order and deleted categories")

    // An earlier day shows what was written on it, whenever it was finished.
    var diary = TodoList()
    let work = diary.addGroup("공부")!
    diary.addGroup("운동")
    let late = diary.add("24일에 적고 25일에 끝낸 일", to: work)!
    let open = diary.add("24일에 적고 못 끝낸 일")!
    let new = diary.add("25일에 적은 일", to: work)!
    diary.edit(late) {
        $0.created = at(24, 23, 59)
        $0.done = at(25, 10)
    }
    diary.edit(open) { $0.created = at(24, 0) }
    diary.edit(new) { $0.created = at(25, 0) }
    func seen(_ day: Date, _ now: Date) -> [UUID] {
        diary.sections(on: day, now: now, calendar: seoul).flatMap(\.items).map(\.id)
    }
    precondition(seen(at(25, 0), at(25, 12)) == [new] && seen(at(26, 0), at(26, 12)).isEmpty)
    precondition(
        seen(at(24, 0), at(26, 12)) == [late, open] && seen(at(24, 18), at(25, 12)) == [late, open])
    precondition(seen(at(25, 0), at(26, 12)) == [new] && seen(at(23, 0), at(26, 12)).isEmpty)
    // Categories without items are only offered today.
    precondition(diary.sections(on: at(25, 0), now: at(26, 12), calendar: seoul).count == 1)
    precondition(diary.days(calendar: seoul) == [at(24, 0), at(25, 0)])
    // An item can move to today or an earlier day, but not ahead.
    let before = diary
    diary.move(open, to: at(27, 9), now: at(26, 12), calendar: seoul)
    diary.move(open, to: at(24, 20), now: at(26, 12), calendar: seoul)
    precondition(diary == before)
    diary.move(open, to: at(26, 0), now: at(26, 12), calendar: seoul)
    diary.move(late, to: at(23, 15), now: at(26, 12), calendar: seoul)
    precondition(seen(at(26, 0), at(26, 12)) == [open] && seen(at(24, 0), at(26, 12)).isEmpty)
    precondition(seen(at(23, 0), at(26, 12)) == [late] && diary.items[0].done == at(25, 10))
    print("PASS to-do items by the day they were written, moving them")

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let file = folder.appendingPathComponent("today.json")
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = TodoStore(file: file)
    var notices = 0
    store.changed = { notices += 1 }
    store.change { $0 = list }
    store.change { _ in }
    precondition(notices == 1 && !store.failed && TodoStore(file: file).list == list)

    try Data("{ broken".utf8).write(to: file)
    let recovered = TodoStore(file: file)
    precondition(recovered.list.items.isEmpty && !recovered.locked)
    recovered.change { $0.add("새 할 일") }
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    precondition(files.count == 2)
    let kept = files.first { $0 != "today.json" }!
    let old = try String(contentsOf: folder.appendingPathComponent(kept), encoding: .utf8)
    precondition(old == "{ broken")
    precondition(TodoStore(file: file).list.items.map(\.title) == ["새 할 일"])

    // An unwritable folder must be reported, and the text stays in memory.
    let blocked = TodoStore(file: file.appendingPathComponent("not-a-folder/today.json"))
    blocked.change { $0.add("저장 안 됨") }
    precondition(blocked.failed && blocked.list.items.count == 1)
    // Neither may an unreadable file that cannot be moved aside be replaced.
    try Data("{ broken".utf8).write(to: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    let locked = TodoStore(file: file)
    locked.change { $0.add("덮어쓰지 않음") }
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    let untouched = try String(contentsOf: file, encoding: .utf8)
    precondition(locked.locked && locked.failed && untouched == "{ broken")
    print("PASS to-do file, broken file kept and failed saves")
}

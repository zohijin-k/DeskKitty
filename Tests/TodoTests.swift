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
    list.toggle(book, now: at(24, 23, 59))
    precondition(titles(list, at(24, 23, 59)) == [["책 읽기", "발표 자료"], ["이끼 사진"], ["도서관 가기"]])
    precondition(list.open == 3 && list.past(at(24, 23, 59), calendar: seoul).isEmpty)
    // The finished item leaves at midnight. The others carry over.
    precondition(titles(list, at(25, 0)) == [["발표 자료"], ["이끼 사진"], ["도서관 가기"]])
    precondition(list.past(at(25, 0), calendar: seoul).map(\.id) == [book])
    list.toggle(book, now: at(25, 9))
    precondition(titles(list, at(25, 9))[0] == ["책 읽기", "발표 자료"])
    list.moveGroup(plants, by: -1)
    list.moveGroup(plants, by: -1)
    precondition(list.groups.map(\.id) == [plants, study])
    list.removeGroup(plants)
    precondition(list.items.first { $0.id == moss }?.group == nil && list.items.count == 4)
    precondition(titles(list, at(25, 9)) == [["책 읽기", "발표 자료"], ["이끼 사진", "도서관 가기"]])
    precondition(TodoList.clean(String(repeating: "a", count: 900)).count == TodoList.titleLength)
    print("PASS to-do categories, midnight, order and deleted categories")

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

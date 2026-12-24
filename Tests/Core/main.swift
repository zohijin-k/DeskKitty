import CoreGraphics
import Darwin
import Foundation

func checkDisplays() {
    let screens = [
        CGRect(x: 0, y: 70, width: 1470, height: 850),
        CGRect(x: -1920, y: -180, width: 1920, height: 1040),
        CGRect(x: 1470, y: 0, width: 1080, height: 1840),
        CGRect(x: 0, y: 956, width: 2560, height: 1380),
        CGRect(x: 0, y: 42, width: 1024, height: 620),
        CGRect(x: 0, y: 0, width: 800, height: 500),
    ]
    let stored = CGRect(x: -1900, y: -120, width: 600, height: 320)
    precondition(DisplayLayout.region(for: stored, screens: []) == nil)
    precondition(DisplayLayout.region(for: stored, screens: [screens[0]]) == screens[0])
    precondition(DisplayLayout.region(for: stored, screens: screens) == screens[1])
    let crossing = CGRect(x: 1430, y: 200, width: 180, height: 90)
    precondition(DisplayLayout.region(for: crossing, screens: screens) == screens[2])
    for area in screens {
        for key in Piece.allCases {
            for proposal in [stored, crossing, CGRect(x: 6000, y: -3000, width: 4800, height: 3600)] {
                for horizontal in [true, false] {
                    let size = horizontal ? CGSize(width: 606, height: 82) : CGSize(width: 240, height: 460)
                    let r = DisplayLayout.bounded(
                        key, proposal, within: area, shelf: size, horizontal: horizontal)
                    let box = key.isCard ? r.insetBy(dx: -8, dy: -4) : r
                    precondition(area.contains(box) && !r.isEmpty)
                    if key == .clock { precondition(abs(r.height - r.width * 216 / 418) <= 1) }
                }
            }
        }
        let occupied = CGRect(x: area.minX + 12, y: area.minY + 12, width: 285, height: 148)
        let moved = DisplayLayout.vacant(occupied, within: area, occupied: [occupied])
        precondition(moved != nil && area.contains(moved!) && !occupied.intersects(moved!))
    }
    print("PASS 288 bounds checks, mixed display origins, overlap, disconnect and reconnect")
}

func checkRecovery() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    let file = root.appendingPathComponent("icons.json")
    let original = root.appendingPathComponent("original")
    let renamed = root.appendingPathComponent("renamed")
    let link = root.appendingPathComponent("alias")
    func hidden(_ url: URL) -> Bool {
        var st = stat()
        precondition(lstat(url.path, &st) == 0)
        return st.st_flags & UInt32(UF_HIDDEN) != 0
    }
    try fm.createDirectory(at: original, withIntermediateDirectories: false)
    try fm.createSymbolicLink(at: link, withDestinationURL: original)
    do {
        let session = IconJournal(file: file)
        session.sync([link], root: root)
        precondition(!hidden(original))
        session.sync([original], root: root)
        precondition(hidden(original) && !session.failed)
        // Drop all descriptors with no shutdown hook, as in a forced quit.
    }
    try fm.moveItem(at: original, to: renamed)
    try fm.createDirectory(at: original, withIntermediateDirectories: false)
    precondition(chflags(original.path, UInt32(UF_HIDDEN)) == 0)
    let reopened = IconJournal(file: file)
    reopened.sync([], root: root)
    precondition(hidden(original) && !hidden(renamed) && reopened.saved.isEmpty)
    reopened.sync([original], root: root)
    reopened.sync([], root: root)
    precondition(hidden(original) && reopened.saved.isEmpty)
    reopened.sync([renamed], root: root)
    let migrated = IconJournal(file: nil, legacy: reopened.saved)
    migrated.sync([], root: root)
    precondition(!hidden(renamed) && migrated.saved.isEmpty)
    try Data("bad JSON".utf8).write(to: file)
    let broken = IconJournal(file: file)
    broken.sync([renamed], root: root)
    precondition(broken.failed && !hidden(renamed))
    let unwritable = IconJournal(file: file.appendingPathComponent("cannot-create"))
    unwritable.sync([renamed], root: root)
    precondition(unwritable.failed && !hidden(renamed))
    print(
        "PASS unclean restart, rename, replacement, user-hidden folder, symlink, migration and journal failure"
    )
}

try checkRecovery()
checkDisplays()
testGarden()
testMemoryPressure()
ScreenProfiles.checkLayouts()
SmartLayout.check()
if let path = CommandLine.arguments.dropFirst().first {
    let page = try String(contentsOfFile: path, encoding: .utf8)
    guard let result = Garden.parse(page) else { fatalError("Unsupported public graph") }
    let counts = result.days.values.compactMap(\.count).count
    print("Live graph:", result.days.count, "dates,", counts, "counts")
    precondition(counts == result.days.count)
}
FocusSession.check()
try testTodoList()

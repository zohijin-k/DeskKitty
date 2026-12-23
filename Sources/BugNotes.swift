import Cocoa

/// Start a local note only on explicit request. No screenshots, paths, commands,
/// account details or automatic reporting.
enum BugNotes {
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/DeskKitty/Bug Notes")
    }
    static func create(in folder: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let file = folder.appendingPathComponent("DeskKitty-\(stamp)-\(UUID().uuidString.prefix(4)).txt")
        let appVersion =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let screens = NSScreen.screens.map { "\(Int($0.frame.width))×\(Int($0.frame.height))" }.joined(
            separator: ", ")
        let record = """
            \(Date().formatted(date: .numeric, time: .standard))  ·  DeskKitty \(appVersion)
            \(ProcessInfo.processInfo.operatingSystemVersionString)  ·  화면 \(screens) pt
            어떤 동작을 했나요?
            어떤 문제가 생겼나요?


            """
        try Data(record.utf8).write(to: file, options: .withoutOverwriting)
        return file
    }

    static func show() {
        do {
            let file = try create(in: folder)
            guard NSWorkspace.shared.open(file) else {
                NSWorkspace.shared.activateFileViewerSelecting([file])
                return
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

import Darwin
import Foundation

/// Persist ownership before hiding a folder. Only a matching device + inode can be
/// restored. Open descriptors also survive renames while the app is running.
final class IconJournal {
    private let file: URL?
    private(set) var saved: [String: String]
    private(set) var handles = [String: Int32]()
    private(set) var failed = false

    init(file: URL?, legacy: [String: String] = [:]) {
        self.file = file
        saved = legacy
        guard let file, FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            saved = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))
        } catch {
            // Preserve an unreadable journal for recovery. Do not hide more folders.
            failed = true
        }
    }

    deinit { for fd in handles.values { close(fd) } }

    @discardableResult
    private func commit(_ records: [String: String]) -> Bool {
        guard !failed else { return false }
        do {
            if let file {
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700])
                try JSONEncoder().encode(records).write(to: file, options: .atomic)
            }
            saved = records
            return true
        } catch {
            failed = true
            return false
        }
    }

    private func identity(_ info: stat) -> String { "\(info.st_dev)-\(info.st_ino)" }

    private func folderID(_ url: URL) -> String? {
        var info = stat()
        guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { return nil }
        return identity(info)
    }

    func conceal(_ urls: [URL]) {
        for url in urls {
            let name = url.lastPathComponent
            guard !failed, handles[name] == nil else { continue }
            let fd = Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { continue }
            defer { if handles[name] == nil { close(fd) } }
            var info = stat()
            guard fstat(fd, &info) == 0 else { continue }
            let id = identity(info)
            guard saved[name] == nil || saved[name] == id else { continue }
            if info.st_flags & UInt32(UF_HIDDEN) != 0 {
                if saved[name] == id { handles[name] = fd }
                continue
            }
            var records = saved
            records[name] = id
            guard commit(records) else { continue }
            if fchflags(fd, info.st_flags | UInt32(UF_HIDDEN)) == 0 {
                handles[name] = fd
            } else {
                records[name] = nil
                commit(records)
            }
        }
    }

    func restore(_ urls: [URL]) {
        for url in urls {
            let name = url.lastPathComponent
            guard let id = saved[name] else { continue }
            let fd =
                handles.removeValue(forKey: name)
                ?? Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            var info = stat()
            guard fstat(fd, &info) == 0, id == identity(info) else { continue }
            if info.st_flags & UInt32(UF_HIDDEN) == 0 || fchflags(fd, info.st_flags & ~UInt32(UF_HIDDEN)) == 0
            {
                var records = saved
                records[name] = nil
                commit(records)
            }
        }
    }

    /// After an unclean exit there are no descriptors. Search only direct siblings,
    /// including hidden ones. A replacement at the old path is never unhidden.
    func sync(_ targets: [URL], root: URL) {
        let parent = root.standardizedFileURL.path
        let eligible = targets.map(\.standardizedFileURL).filter {
            $0.deletingLastPathComponent().path == parent && folderID($0) != nil
        }
        var siblings: [URL]?
        for (name, id) in saved {
            guard !name.isEmpty, !name.contains("/"), name != ".", name != ".." else { continue }
            let original = root.appendingPathComponent(name)
            if eligible.contains(where: { $0.lastPathComponent == name && folderID($0) == id }) { continue }
            if handles[name] == nil && folderID(original) != id {
                if siblings == nil {
                    siblings = try? FileManager.default.contentsOfDirectory(
                        at: root, includingPropertiesForKeys: nil)
                }
                guard let match = siblings?.first(where: { folderID($0) == id }) else { continue }
                // Keep the journal keyed by the old name until the restore succeeds.
                let fd = Darwin.open(match.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                guard fd >= 0 else { continue }
                handles[name] = fd
            }
            restore([original])
        }
        conceal(eligible)
    }
}

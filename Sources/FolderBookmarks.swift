import Cocoa

/// Resolve an existing folder after Finder renames it without reopening a detached volume.
/// The path is a display fallback only. Never use it to act on a replacement folder.
struct PinnedFolder: Codable {
    let id: UUID
    let bookmark: Data
    let originalPath: String
    init(_ folder: URL) throws {
        id = UUID()
        originalPath = folder.path
        bookmark = try folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    func locate() -> URL? {
        var stale = false
        guard
            let url = try? URL(
                resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil,
                bookmarkDataIsStale: &stale),
            !url.pathComponents.contains(".Trash"), directory(url)
        else { return nil }
        return url
    }
}

final class ShortcutList {
    private let store: UserDefaults?
    private let key = "shelfBookmarks"
    private(set) var records: [PinnedFolder] = []
    init(_ store: UserDefaults?) {
        self.store = store
        if let data = store?.data(forKey: key),
            let list = try? PropertyListDecoder().decode([PinnedFolder].self, from: data)
        {
            records = list
        }
    }

    func save() {
        if let data = try? PropertyListEncoder().encode(records) { store?.set(data, forKey: key) }
    }
    var resolved: [ShelfEntry] {
        records.compactMap { pin in pin.locate().map { ShelfEntry(url: $0, pin: pin.id) } }
    }

    @discardableResult func append(_ urls: [URL]) -> Int {
        var paths = Set(
            resolved.map { $0.url.resolvingSymlinksInPath().standardizedFileURL.path })
        var added = 0
        for url in urls where url.isFileURL && directory(url) {
            let path = url.resolvingSymlinksInPath().standardizedFileURL.path
            guard !paths.contains(path) else { continue }
            guard (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) != true,
                let pin = try? PinnedFolder(url), pin.locate() != nil
            else { continue }
            records.append(pin)
            paths.insert(path)
            added += 1
        }
        if added > 0 { save() }
        return added
    }

    func detach(_ entry: ShelfEntry) {
        if let id = entry.pin { remove(id) }
    }

    func remove(_ id: UUID) {
        records.removeAll { $0.id == id }
        save()
    }
}
let shortcutsList = ShortcutList(testing ? nil : prefs)

extension FolderShelf {
    func chooseFolders() {
        DispatchQueue.main.async { [weak self] in
            let chooser = NSOpenPanel()
            chooser.title = "보관함에 폴더 추가"
            chooser.message =
                prefs.bool(forKey: "hideOriginals")
                ? "바탕화면에 있는 폴더는 원래 아이콘을 숨기고 보관함에서 빼면 다시 표시합니다. 폴더 위치는 그대로 유지됩니다."
                : "폴더는 원래 위치에 그대로 두고 보관함에 바로가기를 추가합니다."
            chooser.prompt = "추가"
            chooser.directoryURL = desktop
            chooser.canChooseDirectories = true
            chooser.canChooseFiles = false
            chooser.canCreateDirectories = true
            chooser.allowsMultipleSelection = true
            NSApp.activate(ignoringOtherApps: true)
            chooser.begin { result in
                guard result == .OK, let self else { return }
                if !self.pin(chooser.urls) {
                    let notice = NSAlert()
                    notice.messageText = "추가할 새 폴더가 없어요"
                    notice.informativeText = "이미 등록된 폴더인지, Finder에서 열 수 있는 폴더인지 확인해 주세요."
                    notice.runModal()
                }
            }
        }
    }

    @discardableResult func pin(_ urls: [URL]) -> Bool {
        guard shortcutsList.append(urls) > 0 else { return false }
        if !testing { prefs.set(true, forKey: "shelf") }
        refreshList()
        return true
    }

    func detach(_ entry: ShelfEntry) {
        shortcutsList.detach(entry)
        refreshList()
    }

    func unpin(_ id: UUID) {
        shortcutsList.remove(id)
        refreshList()
    }

    func refreshList() {
        entries = currentFolders()
        face.hovered = nil
        face.needsDisplay = true
        setMode()
        addTips()
        changed?()
    }

    func listMenu() -> NSMenuItem? {
        guard !shortcutsList.records.isEmpty else { return nil }
        let all = NSMenuItem(title: "보관함 폴더 관리", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for pin in shortcutsList.records {
            let url = pin.locate()
            let name =
                url?.lastPathComponent ?? ((pin.originalPath as NSString).lastPathComponent + " (찾을 수 없음)")
            let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
            item.toolTip = url?.path ?? pin.originalPath
            let commands = NSMenu()
            if let url { commands.addItem(Choice("Finder에서 열기", false) { NSWorkspace.shared.open(url) }) }
            if let url {
                addRemovalOptions(ShelfEntry(url: url, pin: pin.id), to: commands)
            } else {
                commands.addItem(Choice("보관함에서만 빼기", false) { [weak self] in self?.unpin(pin.id) })
            }
            item.submenu = commands
            sub.addItem(item)
        }
        all.submenu = sub
        return all
    }
}

extension ShelfFace {
    func droppedFolders(_ sender: NSDraggingInfo) -> [URL] {
        let values =
            sender.draggingPasteboard.readObjects(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return values.filter {
            directory($0) && (try? $0.resourceValues(forKeys: [.isPackageKey]).isPackage) != true
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let possible = sender.draggingSourceOperationMask
        let operation: NSDragOperation =
            possible.contains(.link) ? .link : (possible.contains(.copy) ? .copy : [])
        acceptingDrop = !operation.isEmpty && !droppedFolders(sender).isEmpty
        return acceptingDrop ? operation : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { acceptingDrop = false }
    override func draggingEnded(_ sender: NSDraggingInfo) { acceptingDrop = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        acceptingDrop = false
        return owner?.pin(droppedFolders(sender)) ?? false
    }
}

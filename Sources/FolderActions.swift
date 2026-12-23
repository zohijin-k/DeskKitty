import Cocoa

private func folderIdentity(_ url: URL) -> String? {
    var st = stat()
    guard url.isFileURL, lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { return nil }
    return "\(st.st_dev)-\(st.st_ino)"
}

private enum TrashError: LocalizedError {
    case changed, hidden
    var errorDescription: String? {
        switch self {
        case .changed: return "폴더 이름이나 위치가 바뀌었어요. Finder에서 폴더를 확인해 주세요."
        case .hidden: return "원래 아이콘을 복원할 수 없어 이동을 중단했어요."
        }
    }
}

extension FolderShelf {
    func addRemovalOptions(_ entry: ShelfEntry, to menu: NSMenu) {
        let detach = Choice("보관함에서만 빼기", false) { [weak self] in self?.detach(entry) }
        detach.image = NSImage(systemSymbolName: "minus.circle", accessibilityDescription: nil)
        menu.addItem(detach)
        let id = folderIdentity(entry.url)
        let trash = Choice("휴지통으로 이동…", false) { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self, let id, !testing else { return }
                NSApp.activate(ignoringOtherApps: true)
                do {
                    try self.trashIfConfirmed(
                        entry, expected: id,
                        confirm: {
                            let alert = self.trashDialog(entry)
                            return alert.ask()
                        },
                        move: { url in
                            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                        })
                } catch {
                    let alert = NSAlert()
                    alert.messageText = "폴더를 휴지통으로 옮길 수 없어요"
                    alert.informativeText = error.localizedDescription
                    alert.runModal()
                }
            }
        }
        trash.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
        trash.isEnabled = id != nil
        menu.addItem(trash)
    }

    func trashDialog(_ entry: ShelfEntry) -> FolderConfirmation {
        var anchor = panel.frame
        if let i = entries.firstIndex(where: { $0.url.path == entry.url.path }) {
            let cell = panel.convertToScreen(face.convert(face.cell(i), to: nil))
            anchor.origin.x = cell.minX
            anchor.size.width = cell.width
        }
        return FolderConfirmation(entry, anchor: anchor, screen: panel.screen ?? NSScreen.screens[0])
    }

    /// A confirmation panel runs a nested event loop. Recheck both the inode and the pin
    /// before moving anything, as the target may have been replaced during that interval.
    func trashIfConfirmed(
        _ entry: ShelfEntry, expected: String, confirm: () -> Bool, move: (URL) throws -> Void
    ) throws {
        let url = entry.url
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        let home = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        guard path != "/", path != home, !home.hasPrefix(path + "/"),
            path != desktop.standardizedFileURL.path, folderIdentity(url) == expected
        else { throw TrashError.changed }
        guard confirm() else { return }
        guard folderIdentity(url) == expected else { throw TrashError.changed }
        guard let pin = entry.pin,
            shortcutsList.resolved.contains(where: { $0.pin == pin && $0.url.path == url.path })
        else { throw TrashError.changed }
        let restoreFirst = saved[entry.name] == expected
        if restoreFirst {
            restore([url])
            guard saved[entry.name] == nil else { throw TrashError.hidden }
        }
        do {
            guard folderIdentity(url) == expected else { throw TrashError.changed }
            try move(url)
        } catch {
            if restoreFirst && folderIdentity(url) == expected { conceal([url]) }
            throw error
        }
        detach(entry)
    }

    #if DESKKITTY_TESTS
        func testFolderActions(_ root: URL) throws {
            guard testing else { return }
            let tmp = root.appendingPathComponent("테스트 원본")
            let other = root.appendingPathComponent("테스트 이동 위치")
            try fm.createDirectory(at: tmp, withIntermediateDirectories: false)
            let marker = Data("testing".utf8)
            try marker.write(to: tmp.appendingPathComponent("marker"))
            guard pin([tmp]), let entry = entries.last, let expected = folderIdentity(tmp) else { exit(7) }
            let minus = face.removalMenu(for: entry)
            guard minus.items.map({ $0.title }) == ["보관함에서만 빼기", "휴지통으로 이동…"],
                minus.items.allSatisfy({ $0.isEnabled }), entries.last?.pin == entry.pin,
                folderIdentity(tmp) == expected
            else { exit(15) }
            guard let detachAction = minus.items.first as? Choice else { exit(16) }
            detachAction.performChoice()
            guard entries.isEmpty, folderIdentity(tmp) == expected, pin([tmp]), let entry = entries.last
            else { exit(17) }
            print("PASS minus menu, both choices, no automatic removal, detach preserves original")
            let menu = face.contextMenu(for: entries.count - 1)
            guard menu.item(withTitle: "보관함에서만 빼기") != nil, menu.item(withTitle: "휴지통으로 이동…") != nil,
                trashDialog(entry).checkControls()
            else { exit(8) }
            conceal([tmp])
            try trashIfConfirmed(entry, expected: expected, confirm: { false }, move: { _ in exit(9) })
            guard saved[entry.name] == expected, folderIdentity(tmp) == expected else { exit(10) }
            do {
                try trashIfConfirmed(
                    entry, expected: expected, confirm: { true },
                    move: { _ in throw CocoaError(.fileWriteNoPermission) })
                exit(11)
            } catch let e as CocoaError where e.code == .fileWriteNoPermission {}
            guard saved[entry.name] == expected else { exit(12) }
            try trashIfConfirmed(
                entry, expected: expected, confirm: { true },
                move: { url in
                    guard url.standardizedFileURL.path == tmp.standardizedFileURL.path else { exit(13) }
                    try fm.moveItem(at: tmp, to: other)
                })
            guard try Data(contentsOf: other.appendingPathComponent("marker")) == marker, entries.isEmpty,
                saved.isEmpty
            else { exit(14) }
            print("PASS context menu, cancel, error recovery and simulated folder move")
        }
    #endif

}

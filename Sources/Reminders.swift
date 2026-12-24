import Cocoa
import EventKit

final class ReminderFeed: NSObject {
    let store = EKEventStore()
    weak var card: TileContent?
    var pending = false
    var due = Date.distantPast
    var requestInProgress = false
    var lastMode = -1
    var changed: (() -> Void)?
    init(_ view: TileContent) {
        super.init()
        card = view
        NotificationCenter.default.addObserver(
            self, selector: #selector(remindersChanged), name: .EKEventStoreChanged, object: store)
    }

    @objc func remindersChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.due = Date().addingTimeInterval(0.25) }
    }
    var authorized: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }
    func show(_ count: Int?, _ first: [String] = []) {
        card?.count = count
        card?.lines = first
        card?.needsDisplay = true
        card?.toolTip = "미리 알림 열기"
    }

    func refresh(_ force: Bool = false) {
        if testing { return }
        let mode = prefs.integer(forKey: "reminderDisplay")
        let on = prefs.bool(forKey: cardKeys[2]) && mode > 0
        if !on || mode != lastMode {
            if card?.count != nil { show(nil) }
            lastMode = mode
        }
        guard on, !pending, !requestInProgress, force || Date() >= due else { return }
        due = Date().addingTimeInterval(60)
        guard authorized else {
            show(nil)
            let status = EKEventStore.authorizationStatus(for: .reminder)
            if status == .notDetermined {
                requestInProgress = true
                store.requestFullAccessToReminders { [weak self] ok, error in
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.requestInProgress = false
                        if ok {
                            self.store.reset()
                            self.refresh(true)
                        }
                        self.changed?()
                    }
                }
            }
            return
        }
        // Permission or preview mode can change while EventKit is working.
        // Revalidate both before showing any titles on the desktop.
        pending = true
        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: nil, ending: nil, calendars: nil)
        store.fetchReminders(matching: predicate) { [weak self] items in
            DispatchQueue.main.async {
                guard let self else { return }
                self.pending = false
                guard prefs.integer(forKey: "reminderDisplay") == mode, prefs.bool(forKey: cardKeys[2]),
                    self.authorized
                else {
                    self.show(nil)
                    self.due = .distantPast
                    return
                }
                guard let items else {
                    self.show(nil)
                    return
                }
                var titles = [String]()
                if mode >= 2 {
                    let sorted = items.sorted { a, b in
                        let x = a.dueDateComponents?.date ?? .distantFuture
                        let y = b.dueDateComponents?.date ?? .distantFuture
                        if x != y { return x < y }
                        return (a.creationDate ?? .distantPast) > (b.creationDate ?? .distantPast)
                    }
                    let height = NSScreen.screens.map { $0.visibleFrame.height }.max() ?? 0
                    let limit = ReminderList.titleLimit(
                        mode: mode, screenHeight: max(height, self.card?.tileRect.height ?? 0))
                    titles = sorted.prefix(limit).map { item in
                        let t = (item.title ?? "").components(separatedBy: .newlines).joined(separator: " ")
                            .trimmingCharacters(in: .whitespaces)
                        return t.isEmpty ? "제목 없음" : t
                    }
                }
                self.show(items.count, titles)
            }
        }
    }
}

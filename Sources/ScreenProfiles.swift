import Cocoa

/// A placement belongs to a display, not to a point on the combined desktop.
/// Use logical points from the top left so Dock movement does not move widgets.
struct WidgetDisplay: Equatable {
    let id: String
    let frame: CGRect
    let builtIn: Bool

    static func current() -> [Self] {
        let displays = NSScreen.screens.map { screen -> Self in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            let number = (screen.deviceDescription[key] as? NSNumber)?.uint32Value ?? 0
            let builtIn = CGDisplayIsBuiltin(number) != 0
            let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
            let identity = uuid.map { CFUUIDCreateString(nil, $0) as String } ?? "id-\(number)"
            return Self(id: builtIn ? "internal" : identity, frame: screen.frame, builtIn: builtIn)
        }
        // Identical panels without distinct EDIDs may report the same display UUID.
        return displays.map { display in
            let matches = displays.filter { $0.id == display.id }
            guard matches.count > 1 else { return display }
            let rank = matches.filter {
                $0.frame.minX < display.frame.minX
                    || ($0.frame.minX == display.frame.minX && $0.frame.maxY > display.frame.maxY)
            }.count
            return Self(id: display.id + "-\(rank)", frame: display.frame, builtIn: display.builtIn)
        }
    }
}

struct ScreenProfiles: Codable {
    static let storageKey = "widgetDisplayLayouts.v2"
    struct Placement: Codable {
        var displayID: String
        var local: CGRect
    }
    private var layouts: [String: [Piece: Placement]] = [:]

    // Absent in layouts saved before smart placement was introduced.
    private var pushHistory: [String: PushHistory]?
    func history(on screens: [WidgetDisplay]) -> PushHistory {
        let key = Self.key(screens)
        if layouts[key] != nil { return pushHistory?[key] ?? PushHistory() }
        let external = screens.filter { !$0.builtIn }
        if external.count == 2 { return pushHistory?[Self.key(external)] ?? PushHistory() }
        return PushHistory()
    }

    static func key(_ screens: [WidgetDisplay]) -> String {
        screens.map(\.id).sorted().joined(separator: "|")
    }

    /// If the lid opens, keep the external pair in place until a separate
    /// three-screen arrangement is explicitly saved. Empty layouts are resets.
    private func profile(_ screens: [WidgetDisplay]) -> [Piece: Placement]? {
        let external = screens.filter { !$0.builtIn }
        let pair = external.count == 2 ? layouts[Self.key(external)] : nil
        return layouts[Self.key(screens)] ?? pair
    }

    func owners(_ screens: [WidgetDisplay]) -> [Piece: String] {
        profile(screens)?.mapValues { $0.displayID } ?? [:]
    }

    func resolve(_ screens: [WidgetDisplay]) -> [Piece: CGRect]? {
        guard let saved = profile(screens) else { return nil }
        return saved.compactMapValues { placement in
            guard let display = screens.first(where: { $0.id == placement.displayID }) else { return nil }
            let r = placement.local
            guard [r.minX, r.minY, r.width, r.height].allSatisfy({ $0.isFinite }),
                r.width > 0, r.height > 0
            else { return nil }
            return CGRect(
                x: display.frame.minX + r.minX, y: display.frame.maxY - r.maxY,
                width: r.width, height: r.height)
        }
    }

    mutating func save(
        _ frames: [Piece: CGRect], on screens: [WidgetDisplay], history: PushHistory = PushHistory()
    ) {
        guard !screens.isEmpty else { return }
        if pushHistory == nil { pushHistory = [:] }
        pushHistory?[Self.key(screens)] = history
        let areas = screens.map(\.frame)
        layouts[Self.key(screens)] = frames.compactMapValues { rect in
            guard let region = DisplayLayout.region(for: rect, screens: areas),
                let display = screens.first(where: { $0.frame == region })
            else { return nil }
            let local = CGRect(
                x: rect.minX - region.minX, y: region.maxY - rect.maxY,
                width: rect.width, height: rect.height)
            return Placement(displayID: display.id, local: local)
        }
    }
}

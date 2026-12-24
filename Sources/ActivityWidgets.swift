import Cocoa

private var account: String { Profile.login }
private var profileURL: URL { URL(string: "https://github.com/")!.appendingPathComponent(account) }
private let activityURL = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
private var cacheKey: String { "github.public." + account }
private var gregorian: Calendar { Calendar(identifier: .gregorian) }
func ymd(_ day: Date) -> String {
    let c = gregorian.dateComponents([.year, .month, .day], from: day)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}

extension RAMPressure {
    var tint: NSColor {
        switch self {
        case .normal: return color(0x64e5a1)
        case .warning: return color(0xffd45e)
        case .critical: return color(0xff686e)
        case .unknown: return color(0xbabec7)
        }
    }
}

extension TileContent: NSViewToolTipOwner {
    /// Match the coordinate system used by paintInsight, even at the smallest size.
    var insightScale: CGFloat {
        let t = tileRect
        let reference: CGFloat = kind == 3 ? 244 : 168
        return min(
            t.width / reference, t.height / 104,
            max(1, min(t.width / (reference * 1.25), t.height / 138)))
    }

    var memoryBand: NSRect {
        let height = (tileRect.height - 18 * insightScale) / 3
        return NSRect(
            x: tileRect.minX, y: tileRect.midY - height / 2,
            width: tileRect.width, height: height)
    }

    func installMonitorTips() {
        guard kind == 4 else { return }
        toolTip = nil
        removeAllToolTips()
        let row = memoryBand
        let lower = NSRect(
            x: tileRect.minX, y: tileRect.minY, width: row.width, height: row.minY - tileRect.minY)
        let upper = NSRect(
            x: tileRect.minX, y: row.maxY, width: row.width, height: tileRect.maxY - row.maxY)
        for rect in [lower, row, upper] {
            addToolTip(rect, owner: self, userData: nil)
        }
    }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        guard kind == 4, memoryBand.contains(point) else { return "활성 상태 보기 열기" }
        return stats.memoryDetails(swap: LoadStats.swapUsed())
    }
}

final class Insights {
    let row = CompactRow([3, 4])
    var grass: TileContent { row.cards[0] }
    var monitor: TileContent { row.cards[1] }
    var busy = false, next = Date.distantPast, lastDay = ""
    init() {
        grass.toolTip = "GitHub · @" + account
        monitor.installMonitorTips()
        monitor.setAccessibilityLabel("시스템 모니터 · 활성 상태 보기 열기")
        if !testing, !account.isEmpty, let data = prefs.data(forKey: cacheKey) {
            grass.garden = try? JSONDecoder().decode(Garden.self, from: data)
        }
    }
    // Invalidate the previous request before clearing its cache. A late response must
    // never be displayed or cached as another user's contribution graph.
    private var generation = 0
    func selectLogin(_ name: String) {
        generation += 1
        prefs.removeObject(forKey: cacheKey)
        prefs.set(name, forKey: "githubUser")
        grass.garden = nil
        grass.stale = false
        grass.toolTip = "GitHub · @" + name
        grass.needsDisplay = true
        busy = false
        next = .distantPast
    }

    func refresh(_ cpu: Double?) {
        if prefs.bool(forKey: "monitorOn") {
            let previous = monitor.stats.pressure
            monitor.stats.sample(cpu)
            if previous != monitor.stats.pressure || monitor.accessibilityValue() == nil {
                monitor.setAccessibilityValue("Memory Pressure · " + monitor.stats.pressure.rawValue)
            }
            monitor.needsDisplay = true
        }
        fetch()
    }

    func fetch(_ force: Bool = false) {
        guard !testing, !account.isEmpty, prefs.bool(forKey: "gardenOn"), !busy else { return }
        let today = ymd(Date())
        if today != lastDay {
            lastDay = today
            next = .distantPast
            grass.needsDisplay = true
        }
        guard force || Date() >= next else { return }
        busy = true
        let requestGeneration = generation
        let url = URL(string: "https://github.com/users/" + account + "/contributions")!
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 18)
        req.httpShouldHandleCookies = false
        req.setValue("en-US", forHTTPHeaderField: "Accept-Language")
        req.setValue("DeskKitty/1.6", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        Task { @MainActor [weak self] in
            let result = try? await session.data(for: req)
            session.finishTasksAndInvalidate()
            let data = result?.0
            let response = result?.1
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let model: Garden?
            if ok, let data, data.count <= 4_000_000 {
                model = await Task.detached(priority: .utility) {
                    String(data: data, encoding: .utf8).flatMap(Garden.parse)
                }.value
            } else {
                model = nil
            }
            do {
                guard let self, self.generation == requestGeneration else { return }
                self.busy = false
                self.next = Date().addingTimeInterval(model == nil ? 300 : 900)
                if let model {
                    self.grass.garden = model
                    prefs.set(try? JSONEncoder().encode(model), forKey: cacheKey)
                }
                self.grass.stale = model == nil
                let stamp =
                    self.grass.garden.map {
                        DateFormatter.localizedString(from: $0.fetched, dateStyle: .short, timeStyle: .short)
                    } ?? ""
                self.grass.toolTip = "@" + account + " · " + (model == nil ? "다시 연결 중  " : "업데이트  ") + stamp
                self.grass.needsDisplay = true
            }
        }
    }
}

extension TileContent {
    func openInsight() {
        NSWorkspace.shared.open(kind == 3 ? profileURL : activityURL)
    }

    func paintInsight() {
        let t = tileRect
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let shape = NSBezierPath(roundedRect: t.insetBy(dx: 0.5, dy: 0.5), xRadius: 17, yRadius: 17)
        NSGradient(starting: color(0xffffff, 0.11), ending: color(0x111627, 0.18))!.draw(
            in: shape, angle: 290)
        color(0xffffff, 0.27).setStroke()
        shape.lineWidth = 0.8
        shape.stroke()
        shape.addClip()
        ctx.translateBy(x: t.minX, y: t.minY)
        let scale = insightScale
        ctx.scaleBy(x: scale, y: scale)
        let w = t.width / scale
        let h = t.height / scale
        @discardableResult
        func label(
            _ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight,
            _ tint: C = .white, right: Bool = false
        ) -> CGFloat {
            let f = NSFont.systemFont(ofSize: size, weight: weight)
            let font =
                f.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? f
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: tint]
            let str = text as NSString
            let d = str.size(withAttributes: attrs)
            str.draw(at: P(x: right ? x - d.width : x, y: y - d.height / 2), withAttributes: attrs)
            return d.width
        }
        if kind == 3 {
            let head = h - 20
            let mint = color(0xa7ffdb)
            // Branch mark
            let b = NSBezierPath()
            b.lineWidth = 1.6
            b.lineCapStyle = .round
            b.move(to: P(x: 18, y: head - 5))
            b.line(to: P(x: 18, y: head + 5))
            b.move(to: P(x: 18, y: head - 3))
            b.curve(
                to: P(x: 26, y: head + 3), controlPoint1: P(x: 18, y: head + 1),
                controlPoint2: P(x: 26, y: head - 2))
            mint.setStroke()
            b.stroke()
            for (x, dy) in [(18, 5), (18, -5), (26, 4)] {
                pill(R(x: CGFloat(x) - 2.2, y: head + CGFloat(dy) - 2.2, width: 4.4, height: 4.4), 2.2, mint)
            }
            label("GitHub", 35, head, 14, .bold)
            guard let garden else {
                label(stale ? "Reconnecting…" : "Loading contributions…", 16, h * 0.41, 12, .medium)
                return
            }
            let now = Date()
            let cal = gregorian
            let todays = garden.days[ymd(now)]?.count
            let caption =
                stale
                ? "Cached activity"
                : (todays.map { n in
                    "\(n) \(n == 1 ? "contribution" : "contributions")"
                } ?? "@" + account)
            let captionSize = min(
                12,
                12 * (w - 112)
                    / max(
                        1,
                        (caption as NSString).size(withAttributes: [
                            .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
                        ]).width))
            label(caption, w - 16, head, captionSize, .semibold, color(0xdbffef), right: true)
            let step = min(18, (h - 47) / 7)
            let cols = min(53, Int((w - 30) / step))
            let pitch = (w - 30) / CGFloat(cols)
            let size = min(step, pitch) * 0.79
            let dow = cal.component(.weekday, from: now) - 1
            let palette = [
                color(0xffffff, 0.16), color(0x3c937c), color(0x4fc498), color(0x79eab6), color(0xbfffd6),
            ]
            for col in 0..<cols {
                for row in 0..<7 {
                    let offset = (col + 1 - cols) * 7 + row - dow
                    guard offset <= 0, let d = cal.date(byAdding: .day, value: offset, to: now),
                        let cell = garden.days[ymd(d)], palette.indices.contains(cell.level)
                    else { continue }
                    let x = 15 + (CGFloat(col) + 0.5) * pitch
                    let y = (h - 21) / 2 + CGFloat(3 - row) * step
                    let box = R(x: x - size / 2, y: y - size / 2, width: size, height: size)
                    pill(box, size * 0.24, palette[cell.level], offset == 0 ? .white : nil, 1.2)
                }
            }
        } else {
            let names = ["CPU", "Memory", "Storage"]
            let tints = [color(0x9de7ff), color(0xd2baff), color(0xffd8a4)]
            let values = [stats.cpu, stats.memory, stats.disk]
            let band = (h - 18) / 3
            for i in 0...2 {
                let top = h - 9 - band * CGFloat(i)
                let y = top - band * 0.35
                label(names[i], 16, y, 12, .semibold)
                let numberWidth = label(
                    values[i].map { String(format: "%.0f%%", $0) } ?? "–", w - 16, y, 14, .bold, tints[i],
                    right: true)
                if i == 1 {
                    // Anchor to the measured percentage, including the three-digit case.
                    let dot = R(x: w - 16 - numberWidth - 13, y: y - 3.5, width: 7, height: 7)
                    pill(dot, 3.5, stats.pressure.tint, color(0x121820, 0.24), 0.6)
                }
                let bar = R(x: 16, y: top - band * 0.85, width: w - 32, height: 4.5)
                pill(bar, 2.25, color(0xffffff, 0.18))
                if let value = values[i], value > 0 {
                    var fill = bar
                    fill.size.width = max(2, bar.width * value / 100)
                    pill(fill, 2.25, tints[i])
                }
            }
        }
    }
}

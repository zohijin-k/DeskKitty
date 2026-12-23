import Cocoa

let tileWidth = 180.0
let tileHeight = 90.0
let tileApps = ["Weather", "Calendar", "Reminders"]
let tileNames = ["날씨", "캘린더", "미리 알림", "GitHub 잔디", "시스템 모니터"]
let tileRect = R(x: 8, y: 4, width: 164, height: 82)
let dayNames = ["일", "월", "화", "수", "목", "금", "토"]
struct Conditions: Decodable {
    // Map API names here so drawing code stays independent of the wire format.
    struct Now: Decodable {
        let temperature: Double
        let code: Int
        let isDay: Int
        enum CodingKeys: String, CodingKey {
            case temperature = "temperature_2m"
            case code = "weather_code"
            case isDay = "is_day"
        }
    }

    struct Day: Decodable {
        let highs: [Double]
        let lows: [Double]
        enum CodingKeys: String, CodingKey {
            case highs = "temperature_2m_max"
            case lows = "temperature_2m_min"
        }
    }
    let current: Now, daily: Day
    var style: (String, String) {
        let sun = current.isDay == 1
        switch current.code {
        case 0: return (sun ? "sun.max.fill" : "moon.stars.fill", "맑음")
        case 1, 2: return (sun ? "cloud.sun.fill" : "cloud.moon.fill", "구름 조금")
        case 3: return ("cloud.fill", "흐림")
        case 45, 48: return ("cloud.fog.fill", "안개")
        case 51...57: return ("cloud.drizzle.fill", "이슬비")
        case 61...67, 80...82: return ("cloud.rain.fill", "비")
        case 71...77, 85, 86: return ("cloud.snow.fill", "눈")
        case 95...99: return ("cloud.bolt.rain.fill", "뇌우")
        default: return ("cloud.fill", "날씨")
        }
    }
}
// Card sizes exclude the transparent margin used for the window shadow.
enum CardLayout {
    static let keys = ["weatherScale", "calendarScale", "reminderScale"]
    static let options: [[NSSize]] = [
        [NSSize(width: 142, height: 72), NSSize(width: 164, height: 82), NSSize(width: 188, height: 94)],
        [NSSize(width: 304, height: 64), NSSize(width: 344, height: 82), NSSize(width: 392, height: 90)],
        [NSSize(width: 184, height: 124), NSSize(width: 208, height: 136), NSSize(width: 216, height: 178)],
    ]
    static func size(_ i: Int) -> NSSize {
        let selected =
            prefs.object(forKey: keys[i]) == nil ? (i == 2 ? 2 : 0) : prefs.integer(forKey: keys[i])
        return options[i][min(2, max(0, selected))]
    }

    static func rects(_ f: R) -> [R] {
        let weather = size(0)
        let calendar = size(1)
        let reminders = size(2)
        let col = max(f.maxX, f.minX + calendar.width) + 16
        let first = R(x: col, y: f.maxY - reminders.height, width: reminders.width, height: reminders.height)
        let bottom = min(f.minY, first.minY) - 16 - max(weather.height, calendar.height)
        let week = R(
            x: f.minX, y: bottom + floor(max(0, weather.height - calendar.height) / 2), width: calendar.width,
            height: calendar.height)
        let second = R(
            x: week.maxX + 16, y: bottom + floor(max(0, calendar.height - weather.height) / 2),
            width: weather.width, height: weather.height)
        return [second, week, first].map { $0.insetBy(dx: -8, dy: -4) }
    }
}

var reminderPanelHeight: CGFloat { prefs.integer(forKey: "reminderDisplay") > 2 ? 144 : 90 }

final class TileContent: NSView {
    var tileRect: R { bounds.insetBy(dx: 8, dy: 4) }
    let kind: Int
    var day = Date()
    var weather: Conditions?
    var count: Int?
    var lines = [String]()
    var stats = LoadStats()
    var garden: Garden?
    var stale = false
    init(_ index: Int) {
        kind = index
        super.init(frame: R(x: 0, y: 0, width: tileWidth, height: tileHeight))
        toolTip = tileNames[index] + " 열기"
        setAccessibilityLabel(toolTip)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(tileRect, cursor: .pointingHand) }
    override func mouseUp(with event: NSEvent) {
        guard tileRect.contains(convert(event.locationInWindow, from: nil)) else { return }
        if kind >= 3 {
            openInsight()
            return
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/" + tileApps[kind] + ".app"))
    }

    override func draw(_ rect: R) {
        if kind >= 3 {
            paintInsight()
            return
        }
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        defer { context.restoreGState() }
        let actual = self.tileRect
        let ref: NSSize
        switch kind {
        case 0: ref = NSSize(width: 142, height: 72)
        case 1: ref = NSSize(width: actual.width >= 248 ? 248 : 158, height: actual.width >= 248 ? 62 : 78)
        default: ref = NSSize(width: 164, height: actual.height < 118 ? 82 : 124)
        }
        let lower = min(actual.width / ref.width, actual.height / ref.height)
        let grow = min(actual.width / (ref.width * 1.18), actual.height / (ref.height * 1.45))
        let scale = min(lower, max(1, grow))
        let tileRect = R(x: 8, y: 4, width: actual.width / scale, height: actual.height / scale)
        let bounds = tileRect.insetBy(dx: -8, dy: -4)
        context.translateBy(x: 8 - 8 * scale, y: 4 - 4 * scale)
        context.scaleBy(x: scale, y: scale)
        let radius = 17 / scale
        let path = NSBezierPath(
            roundedRect: tileRect.insetBy(dx: 0.5 / scale, dy: 0.5 / scale), xRadius: radius, yRadius: radius)
        NSGradient(starting: color(0xffffff, 0.12), ending: color(0x131424, 0.12))!.draw(in: path, angle: 290)
        color(0xffffff, 0.25).setStroke()
        path.lineWidth = 0.7
        path.stroke()
        func text(
            _ label: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight = .semibold,
            _ alpha: CGFloat = 1
        ) {
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            let font =
                base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) }
                ?? base
            let a: [NSAttributedString.Key: Any] = [.foregroundColor: color(0xffffff, alpha), .font: font]
            let dims = (label as NSString).size(withAttributes: a)
            (label as NSString).draw(at: P(x: x - dims.width / 2, y: y - dims.height / 2), withAttributes: a)
        }

        func icon(_ name: String, _ x: Double, _ y: Double, _ size: Double, _ tint: C = .white) {
            guard
                let raw = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
            else { return }
            let image = raw.copy() as! NSImage
            image.isTemplate = false
            let target = R(
                x: x - image.size.width / 2, y: y - image.size.height / 2, width: image.size.width,
                height: image.size.height)
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: target)
            ctx.setBlendMode(.sourceIn)
            ctx.setFillColor(tint.cgColor)
            ctx.fill(target)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        if kind == 2 && bounds.height > 120 {
            let lineWidth = tileRect.width - 49
            let top = tileRect.maxY
            let dense = lines.count > 2 && tileRect.height < 155
            let header = top - (dense ? 18 : 25)
            let separator = top - (dense ? 35 : 47)
            let mid = tileRect.midX
            text("미리 알림", 53, header, 14, .bold)
            pill(R(x: 23, y: separator, width: tileRect.width - 30, height: 0.7), 0.35, color(0xffffff, 0.25))
            let contentMid = tileRect.midY - 23
            if let n = count {
                text(
                    n > 999 ? "999+" : String(n), tileRect.maxX - (n > 99 ? 34 : 29), header,
                    n > 99 ? 15 : 22, .bold)
                if n == 0 || lines.isEmpty {
                    icon(
                        n == 0 ? "checkmark.circle" : "checklist", mid, contentMid + 12, 23,
                        n == 0 ? color(0xb3edd6) : .white)
                    text(n == 0 ? "모두 완료" : "남은 할 일", mid, contentMid - 18, 13, .medium)
                } else if lines.count > 2 {
                    let visible = lines.prefix(5)
                    let colors = [0xffbfab, 0x9be1ff, 0xb3edd6, 0xffdf92, 0xd9c2ff]
                    let available = separator - tileRect.minY - (dense ? 8 : 14)
                    let step = min(31, available / CGFloat(visible.count))
                    let font = NSFont.systemFont(ofSize: dense ? 11.8 : 13, weight: .medium)
                    let style = NSMutableParagraphStyle()
                    style.lineBreakMode = .byTruncatingTail
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: font, .foregroundColor: C.white, .paragraphStyle: style,
                    ]
                    for (i, title) in visible.enumerated() {
                        let y = separator - (dense ? 3 : 6) - (CGFloat(i) + 0.5) * step
                        let h = min(step, ceil((title as NSString).size(withAttributes: attrs).height) + 1)
                        let diameter: CGFloat = dense ? 8 : 10
                        pill(
                            R(x: 29 - diameter / 2, y: y - diameter / 2, width: diameter, height: diameter),
                            diameter / 2, .clear, color(colors[i]), 1.45)
                        (title as NSString).draw(
                            in: R(x: 42, y: y - h / 2, width: lineWidth, height: h), withAttributes: attrs)
                    }
                } else {
                    let short = tileRect.height < 155
                    let font = NSFont.systemFont(
                        ofSize: short && lines.count > 1 ? 12.5 : 13.5, weight: .medium)
                    let style = NSMutableParagraphStyle()
                    style.lineBreakMode = .byWordWrapping
                    style.lineSpacing = short ? 0 : 1.5
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: font, .foregroundColor: C.white, .paragraphStyle: style,
                    ]
                    let options: NSString.DrawingOptions = [
                        .usesLineFragmentOrigin, .truncatesLastVisibleLine, .usesFontLeading,
                    ]
                    let space = tileRect.height - 65
                    let gap: CGFloat = short ? 7 : 15
                    let limit = lines.count == 1 ? space : (space - gap) / 2
                    var y = top - 57
                    for (i, title) in lines.prefix(2).enumerated() {
                        let label = title as NSString
                        let extent = label.boundingRect(
                            with: NSSize(width: lineWidth, height: 1000), options: options, attributes: attrs)
                        let height = min(limit, ceil(extent.height) + 1)
                        if lines.count == 1 { y = contentMid + height / 2 }
                        let tint = color(i == 0 ? 0xffbfab : 0x9be1ff)
                        pill(R(x: 24, y: y - 13, width: 10, height: 10), 5, .clear, tint, 1.7)
                        label.draw(
                            with: R(x: 42, y: y - height, width: lineWidth, height: height), options: options,
                            attributes: attrs)
                        y -= height + gap
                    }
                }
            } else {
                icon("list.bullet", Double(tileRect.maxX) - 29, header, 15)
                icon("checklist", mid, contentMid + 12, 23)
                text("목록 열기", mid, contentMid - 18, 13, .medium)
            }
        } else if kind == 1 && bounds.width >= 264 {
            let c = Calendar.autoupdatingCurrent
            let mid = bounds.midY
            let tight = tileRect.height < 75
            let offset: CGFloat = tight ? 11 : 14
            text("\(c.component(.day,from:day))", tight ? 47 : 51, mid + 7, tight ? 26 : 30, .bold)
            text(
                "\(c.component(.month,from:day))월 " + dayNames[c.component(.weekday, from: day) - 1] + "요일",
                tight ? 47 : 51, mid - offset - 5, 11, .medium, 0.9)
            let rule: CGFloat = tight ? 87 : 93
            pill(
                R(x: rule, y: mid - (tight ? 19 : 24), width: 0.65, height: tight ? 38 : 48), 0.32,
                color(0xffffff, 0.25))
            let step = (bounds.width - rule - 25) / 7
            for i in 0..<7 {
                guard let d = c.date(byAdding: .day, value: i, to: day) else { continue }
                let x = rule + 10 + (Double(i) + 0.5) * step
                let dow = c.component(.weekday, from: d) - 1
                if i == 0 {
                    pill(R(x: x - 11, y: mid - offset - 11, width: 22, height: 22), 11, color(0xffffff, 0.29))
                }
                text(dayNames[dow], x, mid + offset, 11, .medium, 0.86)
                text("\(c.component(.day,from:d))", x, mid - offset, 13, i == 0 ? .bold : .semibold)
            }
        } else if kind == 0 {
            let mid = bounds.midY
            let x = tileRect.minX + tileRect.width * 0.245
            let x2 = tileRect.minX + tileRect.width * 0.72
            let pad = tileRect.height * 0.23
            if let w = weather, let high = w.daily.highs.first,
                let low = w.daily.lows.first
            {
                text(Profile.city?.name ?? "날씨", x, mid + pad, 12)
                let temperature = "\(Int(w.current.temperature.rounded()))°"
                text(temperature, x, mid - 10, temperature.count > 3 ? 23 : min(31, tileRect.height * 0.39))
                icon(w.style.0, x2, mid + pad, 17, w.current.code < 2 ? color(0xffe3a3) : .white)
                text(w.style.1, x2, mid - 3, 11)
                text("\(Int(high.rounded()))° / \(Int(low.rounded()))°", x2, mid - pad - 3, 11, .medium, 0.83)
            } else {
                icon("cloud.sun.fill", x, mid, 23)
                text(Profile.city?.name ?? "날씨", x2 - 4, mid + 9, 13)
                text("날씨 앱 열기", x2 - 4, mid - 10, 11, .medium, 0.8)
            }
        } else if kind == 1 {
            context.translateBy(x: (bounds.width - 180) / 2, y: (bounds.height - 90) / 2)
            let c = Calendar.autoupdatingCurrent
            text("\(c.component(.day,from:day))", 50, 53, 30, .bold)
            text(
                "\(c.component(.month,from:day))월 " + dayNames[c.component(.weekday, from: day) - 1] + "요일",
                50, 25, 11, .medium, 0.86)
            pill(R(x: 88, y: 21, width: 0.6, height: 48), 0.3, color(0xffffff, 0.24))
            for i in 1...3 {
                if let d = c.date(byAdding: .day, value: i, to: day) {
                    let y = Double(80 - 17 * i)
                    text(dayNames[c.component(.weekday, from: d) - 1], 110, y, 10, .medium, 0.78)
                    text("\(c.component(.day,from:d))", 139, y, 12)
                }
            }
        } else {
            if let n = count {
                text("미리 알림", 56, 65, 12, .bold, 0.96)
                text(n > 999 ? "999+" : String(n), 143, 65, n > 99 ? 12 : 16, .bold)
                if n == 0 {
                    icon("checkmark.circle", 39, 34, 15, color(0xb3edd6))
                    text("모두 완료", 90, 34, 13, .medium, 0.96)
                } else if lines.isEmpty {
                    text("남은 할 일", 90, 34, 13, .medium, 0.92)
                } else {
                    for (i, title) in lines.prefix(2).enumerated() {
                        let y = CGFloat(42 - i * 18)
                        let style = NSMutableParagraphStyle()
                        style.lineBreakMode = .byTruncatingTail
                        let attrs: [NSAttributedString.Key: Any] = [
                            .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                            .foregroundColor: C.white, .paragraphStyle: style,
                        ]
                        pill(R(x: 24, y: y - 3, width: 6, height: 6), 3, color(i == 0 ? 0xffbfab : 0x9be1ff))
                        if lines.count == 1 {
                            style.lineBreakMode = .byCharWrapping
                            (title as NSString).draw(
                                with: R(x: 36, y: 15, width: 122, height: 34),
                                options: [
                                    .usesLineFragmentOrigin, .truncatesLastVisibleLine, .usesFontLeading,
                                ], attributes: attrs)
                        } else {
                            (title as NSString).draw(
                                in: R(x: 36, y: y - 8, width: 122, height: 16), withAttributes: attrs)
                        }
                    }
                }
            } else {
                for i in 0..<3 {
                    let y = 58.0 - 13 * Double(i)
                    let tint = color([0xffbfa3, 0x92ddff, 0xffdf88][i])
                    pill(R(x: 30, y: y - 3, width: 6, height: 6), 3, tint)
                    pill(R(x: 41, y: y - 1, width: i == 2 ? 14 : 21, height: 2), 1, color(0xffffff, 0.92))
                }
                text("미리 알림", 113, 54, 14)
                text("목록 열기", 113, 34, 11, .medium, 0.84)
            }
        }
    }
}

final class CompactRow {
    let cards: [TileContent]
    var windows = [NSPanel]()
    var lastDate: Date?
    init(_ kinds: [Int] = [0, 1, 2]) {
        cards = kinds.map(TileContent.init)
        for card in cards {
            let panel = NSPanel(
                contentRect: card.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                defer: false)
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            let base = NSVisualEffectView(frame: card.bounds)
            base.material = .hudWindow
            base.appearance = NSAppearance(named: .darkAqua)
            base.state = .active
            base.blendingMode = .behindWindow
            base.maskImage = NSImage(size: card.bounds.size, flipped: false) { r in
                pill(tileRect, 17, .black)
                return true
            }
            base.wantsLayer = true
            base.layer!.cornerRadius = 21
            base.layer!.masksToBounds = true
            base.alphaValue = 0.57
            panel.contentView!.addSubview(base)
            panel.contentView!.addSubview(card)
            panel.title = tileNames[card.kind]
            windows.append(panel)
        }
        if kinds.first == 0 { refreshDate() }
    }
    private var nextWeather = Date.distantPast
    private var weatherAt = Date.distantPast
    /// Refresh immediately after a change, discarding data from the previous city.
    func resetWeather() {
        cards[0].weather = nil
        cards[0].toolTip = "날씨 앱 열기"
        cards[0].needsDisplay = true
        nextWeather = .distantPast
        weatherAt = .distantPast
        updateWeather()
    }

    func updateWeather() {
        guard !testing, prefs.bool(forKey: "showCards"), Date() >= nextWeather, let city = Profile.city,
            let url = city.forecast
        else { return }
        nextWeather = Date().addingTimeInterval(300)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpShouldHandleCookies = false
        Task { @MainActor [weak self] in
            let result = try? await URLSession.shared.data(for: request)
            let data = result?.0
            let response = result?.1
            let model = data.flatMap { try? JSONDecoder().decode(Conditions.self, from: $0) }
            do {
                guard let self, Profile.city?.name == city.name else { return }
                let tile = self.cards[0]
                if let model, (response as? HTTPURLResponse)?.statusCode == 200,
                    !model.daily.highs.isEmpty, !model.daily.lows.isEmpty
                {
                    tile.weather = model
                    self.weatherAt = Date()
                    self.nextWeather = Date().addingTimeInterval(900)
                    let time = DateFormatter.localizedString(
                        from: self.weatherAt, dateStyle: .none, timeStyle: .short)
                    tile.toolTip = city.name + " · Open-Meteo · " + time + " 업데이트"
                } else if Date().timeIntervalSince(self.weatherAt) > 3600 {
                    tile.weather = nil
                    tile.toolTip = "날씨 앱 열기"
                }
                tile.needsDisplay = true
            }
        }
    }

    func refreshDate() {
        updateWeather()
        let now = Date()
        if let lastDate, Calendar.autoupdatingCurrent.isDate(now, inSameDayAs: lastDate) { return }
        cards[1].day = now
        cards[1].needsDisplay = true
        lastDate = now
    }

    func resize(_ i: Int, _ size: NSSize) {
        let w = windows[i]
        let card = cards[i]
        guard card.bounds.size != size else { return }
        w.setContentSize(size)
        card.frame = R(origin: .zero, size: size)
        if let base = w.contentView?.subviews.first as? NSVisualEffectView {
            base.frame = card.frame
            base.maskImage = NSImage(size: size, flipped: false) { r in
                pill(r.insetBy(dx: 8, dy: 4), 17, .black)
                return true
            }
        }
        card.needsDisplay = true
        card.installMonitorTips()
        w.invalidateCursorRects(for: card)
    }

    func place(_ clock: NSWindow) {
        if cornerGrid {
            let rects = CardLayout.rects(clock.frame)
            for (i, w) in windows.enumerated() {
                resize(i, rects[i].size)
                w.setFrameOrigin(rects[i].origin)
                if prefs.bool(forKey: "showCards") { w.orderFrontRegardless() } else { w.orderOut(nil) }
            }
            return
        }
        guard let frame = (clock.screen ?? NSScreen.screens.first)?.visibleFrame else { return }
        let width = 3 * tileWidth
        let x = floor(max(frame.minX, min(frame.maxX - width, clock.frame.midX - width / 2)))
        var y = min(frame.maxY - reminderPanelHeight - 1, clock.frame.maxY + 8)
        if y < clock.frame.maxY { y = max(frame.minY, clock.frame.minY - reminderPanelHeight - 8) }
        for (i, w) in windows.enumerated() {
            resize(i, NSSize(width: 180, height: i == 2 ? reminderPanelHeight : 90))
            w.setFrameOrigin(P(x: x + Double(i) * tileWidth, y: y))
            if prefs.bool(forKey: "showCards") { w.orderFrontRegardless() } else { w.orderOut(nil) }
        }
    }
}

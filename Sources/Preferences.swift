import Cocoa
import UniformTypeIdentifiers

// A separate domain keeps smoke tests out of the user's actual widget layout.
#if DESKKITTY_TESTS
    let testing = true
    let prefs = UserDefaults(suiteName: "org.deskkitty.checks." + UUID().uuidString)!
#else
    let testing = false
    let prefs = UserDefaults.standard
#endif

/// Opt-in network settings. Neither service is contacted on first launch.
enum Profile {
    static func validLogin(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= 39, !name.hasPrefix("-"), !name.hasSuffix("-"),
            !name.contains("--")
        else { return false }
        return name.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45
        }
    }
    static var login: String {
        let raw = prefs.string(forKey: "githubUser") ?? ""
        return validLogin(raw) ? raw : ""
    }

    // Coordinates are representative city centers. Selecting a city never requests GPS access.
    struct City {
        let name: String
        let lat: Double
        let lon: Double
        init(_ name: String, _ lat: Double, _ lon: Double) {
            self.name = name
            self.lat = lat
            self.lon = lon
        }
        var forecast: URL? {
            var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
            url?.queryItems = [
                URLQueryItem(name: "latitude", value: String(lat)),
                URLQueryItem(name: "longitude", value: String(lon)),
                URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
                URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
                URLQueryItem(name: "timezone", value: "auto"),
                URLQueryItem(name: "forecast_days", value: "1"),
            ]
            return url?.url
        }
    }
    static let cities: [City] = [
        City("서울", 37.57, 126.98), City("부산", 35.18, 129.08), City("인천", 37.46, 126.71),
        City("대구", 35.87, 128.60), City("대전", 36.35, 127.38), City("광주", 35.16, 126.85),
        City("울산", 35.54, 129.31), City("세종", 36.48, 127.29), City("수원", 37.26, 127.03),
        City("춘천", 37.88, 127.73), City("강릉", 37.75, 128.88), City("청주", 36.64, 127.49),
        City("천안", 36.82, 127.15), City("전주", 35.82, 127.15), City("목포", 34.81, 126.39),
        City("여수", 34.76, 127.66), City("포항", 36.02, 129.34), City("창원", 35.23, 128.68),
        City("제주", 33.50, 126.53),
    ]
    static var city: City? {
        let selected = prefs.string(forKey: "weatherCity")
        return cities.first { $0.name == selected }
    }
    static var terminalHome: URL {
        if let path = prefs.string(forKey: "terminalHome") {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            if directory(url) { return url }
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }
}

extension DeskApp {
    /// Menus invoke these actions after tracking ends so that the picker receives keyboard focus.
    func chooseGitHub() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "GitHub 잔디"
            alert.informativeText = "공개 기여 기록을 불러올 사용자 이름만 입력하세요. 비워 두면 연결을 해제합니다."
            let field = NSTextField(frame: R(x: 0, y: 0, width: 265, height: 26))
            field.placeholderString = "octocat"
            field.stringValue = Profile.login
            alert.accessoryView = field
            alert.window.initialFirstResponder = field
            alert.addButton(withTitle: "저장")
            alert.addButton(withTitle: "취소")
            while alert.runModal() == .alertFirstButtonReturn {
                let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                guard name.isEmpty || Profile.validLogin(name) else {
                    alert.informativeText = "영문, 숫자, 하이픈만 사용해 주세요. 사용자 이름은 최대 39자입니다."
                    continue
                }
                self.insights.selectLogin(name)
                prefs.set(!name.isEmpty, forKey: "gardenOn")
                self.apply()
                break
            }
        }
    }

    func optionsMenu() -> NSMenuItem {
        let root = NSMenuItem(title: "위젯 설정", action: nil, keyEquivalent: "")
        let menu = NSMenu()
        root.submenu = menu
        let name = Profile.login
        menu.addItem(
            Choice(name.isEmpty ? "GitHub 사용자 이름…" : "GitHub · @" + name + "…", false) { [weak self] in
                self?.chooseGitHub()
            })
        let weather = NSMenuItem(title: "날씨 지역", action: nil, keyEquivalent: "")
        let places = NSMenu()
        weather.submenu = places
        menu.addItem(weather)
        let names = [""] + Profile.cities.map { $0.name }
        for city in names {
            places.addItem(
                Choice(city.isEmpty ? "연결 안 함" : city, (Profile.city?.name ?? "") == city) { [weak self] in
                    prefs.set(city, forKey: "weatherCity")
                    self?.compact.resetWeather()
                    self?.rebuild()
                })
        }
        menu.addItem(.separator())
        menu.addItem(
            Choice("터미널 시작 폴더 선택…", false) { [weak self] in self?.chooseLocation(applications: false) })
        menu.addItem(
            Choice("터미널 시작 폴더를 홈으로", false) { [weak self] in
                prefs.removeObject(forKey: "terminalHome")
                guard let self else { return }
                for console in self.consoles.values { console.useStartDirectory() }
            })
        menu.addItem(.separator())
        menu.addItem(
            Choice("보조 Dock 앱 선택…", false) { [weak self] in self?.chooseLocation(applications: true) })
        menu.addItem(
            Choice("보조 Dock 기본값 복원", false) { [weak self] in
                prefs.removeObject(forKey: "dockApps")
                self?.reloadDock()
            })
        return root
    }

    private func reloadDock() {
        dock.hide()
        dock = SideDock()
    }

    private func chooseLocation(applications: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let picker = NSOpenPanel()
            picker.canChooseFiles = applications
            picker.canChooseDirectories = !applications
            picker.allowsMultipleSelection = applications
            picker.title = applications ? "보조 Dock 앱 교체" : "터미널 시작 폴더"
            picker.message =
                applications ? "앱을 최대 6개 선택하세요. Finder와 다운로드는 유지됩니다." : "실행 중인 명령이 있으면 종료 후 ↻ 버튼으로 이동하세요."
            picker.directoryURL = applications ? URL(fileURLWithPath: "/Applications") : Profile.terminalHome
            if applications { picker.allowedContentTypes = [.applicationBundle] }
            NSApp.activate(ignoringOtherApps: true)
            guard picker.runModal() == .OK, let url = picker.url else { return }
            if applications {
                guard picker.urls.count <= 6 else {
                    let notice = NSAlert()
                    notice.messageText = "앱을 6개 이하로 선택해 주세요."
                    notice.runModal()
                    return
                }
                prefs.set(picker.urls.map { $0.path }, forKey: "dockApps")
                self.reloadDock()
            } else {
                prefs.set(url.path, forKey: "terminalHome")
                for console in self.consoles.values { console.useStartDirectory() }
            }
        }
    }
}

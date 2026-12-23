import Cocoa

final class Choice: NSMenuItem {
    var handler: () -> Void
    init(_ name: String, _ checked: Bool, _ action: @escaping () -> Void) {
        handler = action
        super.init(title: name, action: #selector(performChoice), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }
    required init(coder: NSCoder) { fatalError() }
    @objc func performChoice() { handler() }
}

extension DeskApp {
    /// Accessory apps do not get an Edit menu from a storyboard. Install the
    /// responder-chain actions so paste and select-all work in the account field.
    func configureEditMenu() {
        let main = NSMenu()
        let item = NSMenuItem()
        main.addItem(item)
        let edit = NSMenu(title: "편집")
        item.submenu = edit
        for (title, action, key) in [
            ("잘라내기", #selector(NSText.cut(_:)), "x"), ("복사", #selector(NSText.copy(_:)), "c"),
            ("붙여넣기", #selector(NSText.paste(_:)), "v"), ("전체 선택", #selector(NSText.selectAll(_:)), "a"),
        ] {
            edit.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }

}

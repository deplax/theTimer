import AppKit

/// 메뉴바 앱(LSUIElement)은 화면 위 메뉴가 보이지 않지만, 단축키는 이 메뉴를 거쳐 동작한다.
/// 메뉴가 없으면 ⌘Q·⌘W·⌘,는 물론 입력창의 ⌘C·⌘V·⌘A·⌘Z도 듣지 않는다.
/// - ⌘Q: 앱 종료
/// - ⌘W: 지금 창만 닫기 (플로팅 창은 숨기기). 앱은 메뉴바에 남는다.
enum MainMenu {
    static func install(showSettings: @escaping @MainActor () -> Void) {
        let main = NSMenu()

        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(title: String(localized: "Settings…"), action: #selector(MenuAction.fire),
                                      keyEquivalent: ",")
        let settingsAction = MenuAction(showSettings)
        settingsItem.target = settingsAction
        settingsItem.representedObject = settingsAction
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: String(localized: "Quit The Timer"),
                                   action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        main.addItem(submenuItem(appMenu))

        let fileMenu = NSMenu(title: String(localized: "File"))
        fileMenu.addItem(NSMenuItem(title: String(localized: "Close Window"),
                                    action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        main.addItem(submenuItem(fileMenu))

        let edit = NSMenu(title: String(localized: "Edit"))
        edit.addItem(NSMenuItem(title: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: String(localized: "Select All"),
                                action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        main.addItem(submenuItem(edit))

        NSApp.mainMenu = main
    }

    private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem()
        item.submenu = menu
        return item
    }
}

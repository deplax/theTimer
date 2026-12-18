import AppKit
import SwiftUI
import TimerCore

/// 메뉴바 앱. Dock 아이콘이 없고(LSUIElement), 창을 모두 닫아도 메뉴바에 남는다.
/// (이전 앱의 B6·B7: 트레이 아이콘을 지우면 돌아올 길이 없고, 창 닫기 동작이 서로 충돌하던 문제)
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController?
    /// 입력 패널을 연다(제어 센터의 "새 타이머" 등).
    static var openInput: (@MainActor () -> Void)?
    private var windows: WindowCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if DebugVisualRender.isRequested {
            DebugVisualRender.run()
            return
        }
        if DebugNotificationTest.isRequested {
            DebugNotificationTest.shared.run()
            return
        }
        #endif
        let controller = TimerController.shared
        let settings = AppSettings.shared
        let windows = WindowCoordinator(controller: controller, settings: settings)
        self.windows = windows
        statusItem = StatusItemController(controller: controller, settings: settings, windows: windows)
        AppDelegate.openInput = { [weak self] in self?.statusItem?.openPopover() }
        MainMenu.install { [weak windows] in windows?.showSettings() }
        #if DEBUG
        DebugSnapshot.runIfRequested { [weak self] target in
            switch target {
            case "popover": self?.statusItem?.togglePopover()
            case "settings": self?.windows?.showSettings()
            case "log": DebugSnapshot.extraLog += self?.statusItem?.debugState ?? ""
            case "popoverwindow":
                guard let windows = self?.windows else { return }
                let model = PopoverModel()
                let view = PopoverView(model: model, controller: controller, settings: settings,
                                       windows: windows, close: {})
                let window = NSWindow(contentViewController: NSHostingController(rootView: view))
                window.title = "Popover"
                window.makeKeyAndOrderFront(nil)
                DebugSnapshot.retained.append(window)
            default: break
            }
        }
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Finder나 Spotlight에서 앱을 다시 열면 입력 팝오버를 띄운다.
    /// 메뉴바 항목이 가려져 있어도 이 길로 항상 돌아올 수 있다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusItem?.togglePopover()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            URLCommand(url: url)?.perform(on: TimerController.shared, windows: windows)
        }
    }
}

/// `thetimer://start?d=25m&name=Tea`, `thetimer://start/25m`, `thetimer://pause`, `resume`, `toggle`,
/// `stop`, `stopall`, `add?d=5m`, `show`, `stopwatch`
/// 이름(`name=`)을 주면 그 이름의 타이머에, 없으면 기본 타이머(메뉴바에 보이는 것)에 적용한다.
struct URLCommand {
    enum Kind: String { case start, pause, resume, toggle, stop, stopall, add, show, stopwatch, new }
    let kind: Kind
    let argument: String?

    init?(url: URL) {
        guard url.scheme?.lowercased() == "thetimer",
              let host = url.host()?.lowercased(), let kind = Kind(rawValue: host) else { return nil }
        self.kind = kind
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        let fromQuery = query?.first { ["d", "duration", "t", "time"].contains($0.name) }?.value
        let fromPath = url.pathComponents.dropFirst().first.flatMap { $0.removingPercentEncoding }
        argument = fromQuery ?? fromPath
        name = query?.first { $0.name == "name" }?.value
    }

    let name: String?

    func perform(on controller: TimerController, windows: WindowCoordinator?) {
        let target = name.flatMap { n in controller.items.last { $0.session?.name == n }?.id } ?? controller.primaryID
        switch kind {
        case .start:
            if let argument { controller.submit([argument, name].compactMap { $0 }.joined(separator: " ")) }
        case .stopwatch:
            controller.submit(["sw", name].compactMap { $0 }.joined(separator: " "))
        case .add:
            // "5m"은 더하기, "-5m"은 빼기. 입력창의 +5 / -5와 같은 규칙.
            if let argument {
                let signed = argument.hasPrefix("-") || argument.hasPrefix("+") ? argument : "+" + argument
                controller.submit(signed, target: target)
            }
        case .pause:
            if controller.session(target)?.isRunning == true { controller.togglePause(target) }
        case .resume:
            if controller.session(target)?.isPaused == true { controller.togglePause(target) }
        case .toggle:
            controller.togglePause(target)
        case .stop:
            controller.delete(target)
        case .stopall:
            controller.deleteAll()
        case .new:
            AppDelegate.openInput?()
        case .show:
            if AppSettings.shared.showFloatingWindow == false { windows?.toggleFloating() }
        }
    }
}

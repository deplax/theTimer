import AppKit
import SwiftUI
import TimerCore

/// 메뉴바 앱. Dock 아이콘이 없고(LSUIElement), 창을 모두 닫아도 메뉴바에 남는다.
/// (이전 앱의 B6·B7: 트레이 아이콘을 지우면 돌아올 길이 없고, 창 닫기 동작이 서로 충돌하던 문제)
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController?
    private var windows: WindowCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = TimerController.shared
        let settings = AppSettings.shared
        let windows = WindowCoordinator(controller: controller, settings: settings)
        self.windows = windows
        statusItem = StatusItemController(controller: controller, settings: settings, windows: windows)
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

/// `thetimer://start?d=25m`, `thetimer://start/25m`, `thetimer://pause`, `resume`, `toggle`,
/// `stop`, `add?d=5m`, `show`
struct URLCommand {
    enum Kind: String { case start, pause, resume, toggle, stop, add, show }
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
    }

    func perform(on controller: TimerController, windows: WindowCoordinator?) {
        switch kind {
        case .start:
            if let argument { controller.submit(argument) }
        case .add:
            // "5m"은 더하기, "-5m"은 빼기. 입력창의 +5 / -5와 같은 규칙.
            if let argument {
                let signed = argument.hasPrefix("-") || argument.hasPrefix("+") ? argument : "+" + argument
                controller.submit(signed)
            }
        case .pause:
            if controller.session?.isRunning == true { controller.togglePause() }
        case .resume:
            if controller.session?.isPaused == true { controller.togglePause() }
        case .toggle:
            controller.togglePause()
        case .stop:
            controller.stop()
        case .show:
            if AppSettings.shared.showFloatingWindow == false { windows?.toggleFloating() }
        }
    }
}

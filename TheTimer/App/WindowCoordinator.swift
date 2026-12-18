import AppKit
import SwiftUI

/// 플로팅 창과 설정 창을 관리한다.
final class WindowCoordinator {
    private let controller: TimerController
    private let settings: AppSettings
    private var panel: FloatingPanel?
    private var settingsWindow: NSWindow?
    private static let frameName = "TheTimerFloatingPanel"

    init(controller: TimerController, settings: AppSettings) {
        self.controller = controller
        self.settings = settings
        observeForever { [weak self] in self?.applySettings() }
    }

    // MARK: Floating

    func toggleFloating() {
        settings.showFloatingWindow.toggle()
    }

    /// 설정이 바뀌면 창을 보이거나 숨기고, 항상 위·불투명도를 맞춘다. 모두 저장된 값에서 온다.
    private func applySettings() {
        let show = settings.showFloatingWindow
        let onTop = settings.alwaysOnTop
        let opacity = settings.windowOpacity
        if show {
            let panel = self.panel ?? makePanel()
            panel.level = onTop ? .floating : .normal
            panel.alphaValue = max(0.2, min(1, opacity))
            if !panel.isVisible {
                panel.ensureOnScreen()
                panel.orderFrontRegardless()
            }
        } else if let panel, panel.isVisible {
            panel.saveFrame(usingName: Self.frameName)
            panel.orderOut(nil)
        }
    }

    private func makePanel() -> FloatingPanel {
        let panel = FloatingPanel()
        let root = FloatingTimerView(controller: controller, settings: settings, windows: self)
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.onHide = { [weak self] in self?.settings.showFloatingWindow = false }
        panel.onSettings = { [weak self] in self?.showSettings() }
        // 위치·크기는 macOS가 저장한다. 움직일 때마다 직접 디스크에 쓰지 않는다. (이전 앱의 B11)
        if !panel.setFrameUsingName(Self.frameName) {
            panel.center()
        }
        panel.setFrameAutosaveName(Self.frameName)
        self.panel = panel
        return panel
    }

    /// 높이를 정하면 비율(약 2.4:1)을 유지하며 크기를 바꾼다. 가운데를 기준으로.
    func resizeFloating(height: CGFloat) {
        guard let panel else { return }
        let old = panel.frame
        let size = NSSize(width: (height * 2.4).rounded(), height: height)
        let frame = NSRect(x: old.midX - size.width / 2, y: old.midY - size.height / 2,
                           width: size.width, height: size.height)
        panel.setFrame(frame, display: true, animate: true)
        panel.ensureOnScreen()
    }

    // MARK: Settings

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
                                  styleMask: [.titled, .closable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = String(localized: "The Timer Settings")
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(
                rootView: SettingsView(settings: settings, controller: controller))
            window.center()
            window.setFrameAutosaveName("TheTimerSettings")
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

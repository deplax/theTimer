import AppKit
import SwiftUI
import TimerCore

/// 메뉴바 항목. 실행 중에는 아이콘 없이 숫자만, 쉬고 있을 때만 작은 아이콘을 보인다.
/// 왼쪽 클릭: 입력 팝오버 / 오른쪽 클릭: 메뉴 / 스크롤: 시간 더하기·빼기
final class StatusItemController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let controller: TimerController
    private let settings: AppSettings
    private let windows: WindowCoordinator
    private var scrollMonitor: Any?
    private var scrollAccumulator: CGFloat = 0
    private var blinkTimer: Timer?
    private var blinkOn = true
    private let popoverModel = PopoverModel()

    init(controller: TimerController, settings: AppSettings, windows: WindowCoordinator) {
        self.controller = controller
        self.settings = settings
        self.windows = windows
        super.init()

        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }
        item.autosaveName = "TheTimerStatusItem"

        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: PopoverView(model: popoverModel, controller: controller, settings: settings,
                                  windows: windows, close: { [weak self] in self?.popover.performClose(nil) }))

        // 메뉴바 숫자 위에서 스크롤하면 시간을 더하거나 뺀다.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let window = self.item.button?.window, event.window === window else { return event }
            self.scrolled(event)
            return nil
        }

        observeForever { [weak self] in self?.refresh() }
    }

    #if DEBUG
    var debugState: String {
        let b = item.button
        return "statusItem visible=\(item.isVisible) length=\(item.length) buttonFrame=\(b?.frame ?? .zero) "
            + "windowFrame=\(b?.window?.frame ?? .zero) screen=\(b?.window?.screen?.frame ?? .zero) "
            + "thickness=\(NSStatusBar.system.thickness) title=\(b?.attributedTitle.string ?? "-") "
            + "occlusionVisible=\(b?.window?.occlusionState.contains(.visible) ?? false)\n"
    }
    #endif

    // MARK: - Drawing

    private func refresh() {
        guard let button = item.button else { return }
        let p = TimerPresentation(controller: controller, settings: settings)
        updateBlinking(p.blinking)

        button.appearsDisabled = p.isPaused
        button.setAccessibilityLabel(p.accessibilityLabel)
        button.toolTip = p.hasSession ? p.accessibilityLabel : String(localized: "The Timer — click to start")

        if !p.hasSession {
            button.image = Self.idleImage
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
            return
        }

        if settings.menuBarMode == .ring {
            button.image = RingImage.make(progress: p.progress, faded: p.blinking && !blinkOn)
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
            return
        }

        button.image = nil
        button.imagePosition = .noImage
        button.attributedTitle = title(for: p)
    }

    private func title(for p: TimerPresentation) -> NSAttributedString {
        // 전각 문자 대신 시스템 폰트의 고정폭 숫자를 쓴다. 메뉴바 기본 글자와 같은 크기·굵기.
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        var color: NSColor? = switch p.tone {
        case .accent: settings.accent.nsColor
        case .rest: .systemTeal
        default: nil   // nil이면 메뉴바가 알아서 밝기·색을 맞춘다
        }
        if p.blinking && !blinkOn {
            color = (color ?? .labelColor).withAlphaComponent(0.2)
        }
        var base: [NSAttributedString.Key: Any] = [.font: font, .baselineOffset: 0]
        if let color { base[.foregroundColor] = color }
        let result = NSMutableAttributedString(string: p.text, attributes: base)
        if p.colonDimmed {
            let ns = p.text as NSString
            var search = NSRange(location: 0, length: ns.length)
            while true {
                let r = ns.range(of: ":", options: [], range: search)
                if r.location == NSNotFound { break }
                result.addAttribute(.foregroundColor, value: (color ?? .labelColor).withAlphaComponent(0.3), range: r)
                search = NSRange(location: r.location + 1, length: ns.length - r.location - 1)
            }
        }
        return result
    }

    private static let idleImage: NSImage? = {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        let image = NSImage(systemSymbolName: "timer", accessibilityDescription: "The Timer")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }()

    private func updateBlinking(_ blinking: Bool) {
        if blinking, blinkTimer == nil {
            blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.blinkOn.toggle()
                    self.refresh()
                }
            }
        } else if !blinking, let timer = blinkTimer {
            timer.invalidate()
            blinkTimer = nil
            blinkOn = true
        }
    }

    // MARK: - Input

    @objc private func clicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRight = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        // 울리는 중이면 첫 클릭은 알람 확인만 한다.
        if controller.isAlarming, !isRight {
            controller.acknowledge()
            return
        }
        if isRight {
            showMenu()
        } else {
            togglePopover()
        }
    }

    func togglePopover() {
        guard let button = item.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popoverModel.reset()
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func scrolled(_ event: NSEvent) {
        guard controller.session != nil else { return }
        var delta = event.scrollingDeltaY
        if event.isDirectionInvertedFromDevice { delta = -delta }
        let steps: Int
        if event.hasPreciseScrollingDeltas {
            scrollAccumulator += delta
            let threshold: CGFloat = 14
            steps = Int(scrollAccumulator / threshold)
            scrollAccumulator -= CGFloat(steps) * threshold
        } else {
            steps = delta > 0 ? 1 : delta < 0 ? -1 : 0
        }
        guard steps != 0 else { return }
        // 손가락(휠)을 위로 올리면 시간이 늘어난다.
        controller.adjust(by: TimeInterval(steps * max(1, settings.scrollStepMinutes) * 60))
    }

    // MARK: - Menu

    private func showMenu() {
        let menu = buildMenu()
        menu.delegate = self
        item.menu = menu
        item.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        item.menu = nil
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        if let session = controller.session {
            if !session.isFinished {
                menu.addItem(action(session.isPaused ? String(localized: "Resume") : String(localized: "Pause"),
                                    symbol: session.isPaused ? "play" : "pause") { [weak self] in
                    self?.controller.togglePause()
                })
            }
            menu.addItem(action(String(localized: "Add 1 Minute"), symbol: "plus") { [weak self] in
                self?.controller.adjust(by: 60)
            })
            menu.addItem(action(String(localized: "Add 5 Minutes"), symbol: "plus") { [weak self] in
                self?.controller.adjust(by: 300)
            })
            menu.addItem(action(String(localized: "Stop"), symbol: "xmark") { [weak self] in
                self?.controller.stop()
            })
            menu.addItem(.separator())
        }
        let windowItem = action(settings.showFloatingWindow ? String(localized: "Hide Floating Timer")
                                                            : String(localized: "Show Floating Timer"),
                                symbol: "macwindow") { [weak self] in
            self?.windows.toggleFloating()
        }
        menu.addItem(windowItem)
        let pin = action(String(localized: "Keep on Top"), symbol: "pin") { [weak self] in
            self?.settings.alwaysOnTop.toggle()
        }
        pin.state = settings.alwaysOnTop ? .on : .off
        pin.isEnabled = settings.showFloatingWindow
        menu.addItem(pin)
        menu.addItem(.separator())
        let prefs = action(String(localized: "Settings…"), symbol: "gearshape") { [weak self] in
            self?.windows.showSettings()
        }
        prefs.keyEquivalent = ","
        menu.addItem(prefs)
        let quit = action(String(localized: "Quit The Timer"), symbol: nil) {
            NSApp.terminate(nil)
        }
        quit.keyEquivalent = "q"
        menu.addItem(quit)
        return menu
    }

    private func action(_ title: String, symbol: String?, _ handler: @escaping @MainActor () -> Void) -> NSMenuItem {
        let target = MenuAction(handler)
        let item = NSMenuItem(title: title, action: #selector(MenuAction.fire), keyEquivalent: "")
        item.target = target
        item.representedObject = target
        if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return item
    }
}

/// 메뉴 항목의 동작을 클로저로 건다. 항목이 이 객체를 붙잡고(representedObject) 있으므로 함께 해제된다.
final class MenuAction: NSObject {
    private let handler: @MainActor () -> Void
    init(_ handler: @escaping @MainActor () -> Void) { self.handler = handler }
    @objc func fire() { handler() }
}

/// 관찰 중인 값이 바뀔 때마다 `apply`를 다시 부른다. AppKit 쪽을 Observation에 연결한다.
@MainActor
func observeForever(_ apply: @escaping @MainActor () -> Void) {
    withObservationTracking {
        apply()
    } onChange: {
        Task { @MainActor in observeForever(apply) }
    }
}

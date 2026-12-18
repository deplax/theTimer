import AppKit
import SwiftUI
import TimerCore

/// 메뉴바 항목. 실행 중에는 아이콘 없이 숫자만, 쉬고 있을 때만 작은 아이콘을 보인다.
/// 왼쪽 클릭: 입력 팝오버 / 오른쪽 클릭: 메뉴 / 스크롤: 시간 더하기·빼기
final class StatusItemController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let dropdown = DropdownPanel()
    /// 패널 밖(메뉴바 항목 포함)을 눌러 닫힌 직후의 같은 클릭이 패널을 다시 여는 것을 막는다.
    private var lastDismissed = Date.distantPast
    private let controller: TimerController
    private let settings: AppSettings
    private let windows: WindowCoordinator
    private var scrollMonitor: Any?
    private var globalScrollMonitor: Any?
    private var scrollAccumulator: CGFloat = 0
    /// 쉬고 있을 때 스크롤로 고르는 중인 길이(분). 클릭하면 시작한다.
    private var pickedMinutes: Int?
    private var pickTimeout: DispatchWorkItem?
    /// 스크롤로 시간을 바꾼 직후 잠깐 강조한다.
    private var highlightUntil = Date.distantPast
    private var blinkTimer: Timer?
    private var blinkOn = true
    private let popoverModel = PopoverModel()
    /// 메뉴가 열려 있는 동안에는 메뉴바 숫자를 갱신하지 않는다(메뉴가 흔들리지 않게).
    private var menuOpen = false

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
        if !AppDefaults.isSnapshotMode { item.autosaveName = "TheTimerStatusItem" }

        let hosting = NSHostingController(
            rootView: PopoverView(model: popoverModel, controller: controller, settings: settings,
                                  windows: windows, close: { [weak self] in self?.dropdown.dismiss() }))
        hosting.sizingOptions = [.preferredContentSize]
        dropdown.contentViewController = hosting
        dropdown.onDismiss = { [weak self] in self?.lastDismissed = .now }

        // 메뉴바 숫자 위에서 스크롤하면 시간을 더하거나 뺀다.
        // 메뉴바 창이 이벤트를 받지 못하는 경우(앱이 비활성일 때 등)도 있어 앱 밖 스크롤도 마우스 위치로 거른다.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.isOverButton else { return event }
            self.scrolled(event)
            return nil
        }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.isOverButton else { return }
                self.scrolled(event)
            }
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
        // 관찰을 이어 가려면 값은 항상 읽는다. 그리기만 건너뛴다.
        let primary = controller.primary
        let p = TimerPresentation(item: primary, controller: controller, settings: settings, menuBar: true)
        let mode = settings.menuBarMode
        let count = controller.items.count
        let showCount = settings.menuBarShowsCount
        _ = settings.accent
        guard !menuOpen else { return }
        updateBlinking(p.blinking)

        button.appearsDisabled = p.isPaused
        button.setAccessibilityLabel(p.accessibilityLabel)
        button.toolTip = p.hasSession ? p.accessibilityLabel : String(localized: "The Timer — click to start")

        if let minutes = pickedMinutes, !p.hasSession {
            button.image = nil
            button.imagePosition = .noImage
            button.attributedTitle = NSAttributedString(string: "\(minutes)′", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
                .foregroundColor: NSColor.secondaryLabelColor,
            ])
            button.toolTip = String(localized: "Click to start")
            return
        }

        if !p.hasSession {
            button.image = Self.idleImage
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
            return
        }

        let suffix = showCount && count > 1 ? " ·\(count)" : ""
        if mode != .digits {
            button.image = mode == .ring ? RingImage.make(progress: p.progress, faded: p.blinking && !blinkOn)
                                         : RingImage.pie(progress: p.progress, faded: p.blinking && !blinkOn)
            button.attributedTitle = suffix.isEmpty ? NSAttributedString(string: "") : countText(suffix)
            button.imagePosition = suffix.isEmpty ? .imageOnly : .imageLeading
            return
        }

        button.image = nil
        button.imagePosition = .noImage
        let title = NSMutableAttributedString(attributedString: self.title(for: p))
        if !suffix.isEmpty { title.append(countText(suffix)) }
        button.attributedTitle = title
    }

    /// 타이머 개수: 작고 흐리게
    private func countText(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor,
        ])
    }

    private func title(for p: TimerPresentation) -> NSAttributedString {
        // 전각 문자 대신 시스템 폰트의 고정폭 숫자를 쓴다. 메뉴바 기본 글자와 같은 크기·굵기.
        // 메뉴바는 색을 쓰지 않는다. 스크롤로 바꾼 직후에만 잠깐 굵게.
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize,
                                                    weight: Date.now < highlightUntil ? .bold : .regular)
        // nil이면 메뉴바가 알아서 밝기·색을 맞춘다
        var color: NSColor? = nil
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
        if let minutes = pickedMinutes {
            pickedMinutes = nil
            pickTimeout?.cancel()
            if !isRight {
                _ = controller.submit("\(minutes)m")
                refresh()
                return
            }
        }
        if isRight {
            showMenu()
        } else {
            togglePopover()
        }
    }

    func openPopover() {
        if !dropdown.isVisible { togglePopover() }
    }

    func togglePopover() {
        if dropdown.isVisible {
            dropdown.dismiss()
            return
        }
        guard Date.now.timeIntervalSince(lastDismissed) > 0.3 else { return }
        popoverModel.reset()
        dropdown.contentViewController?.view.layoutSubtreeIfNeeded()
        positionDropdown()
        dropdown.makeKeyAndOrderFront(nil)
    }

    /// 메뉴바 항목 바로 아래, 가운데 정렬. 화면 밖으로 나가지 않게 맞춘다.
    /// 메뉴바 항목이 가려져 있으면(메뉴바가 꽉 찼을 때 등) 주 화면 위쪽 가운데에 띄운다.
    private func positionDropdown() {
        let size = dropdown.contentViewController?.view.fittingSize ?? dropdown.frame.size
        var anchor: NSRect?
        if let button = item.button, let window = button.window, window.frame.height > 0 {
            anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        }
        let screen = item.button?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let area = screen?.visibleFrame else { return }
        let top = (anchor?.minY ?? area.maxY) - 5
        let centerX = anchor?.midX ?? area.midX
        let x = min(max(centerX - size.width / 2, area.minX + 8), area.maxX - size.width - 8)
        dropdown.anchorTop = top
        dropdown.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    /// 마우스가 메뉴바 항목 위에 있는지(화면 좌표).
    private var isOverButton: Bool {
        guard let button = item.button, let window = button.window, window.frame.height > 0 else { return false }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        return rect.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation)
    }

    private func scrolled(_ event: NSEvent) {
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
        guard let id = controller.primaryID else {
            pickDuration(by: steps)
            return
        }
        guard controller.session(id)?.isStopwatch == false else { return }
        controller.adjust(id, by: TimeInterval(steps * max(1, settings.scrollStepMinutes) * 60))
        highlightUntil = .now + 1.2
        refresh()
        DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 1.3) { [weak self] in self?.refresh() }
    }

    /// 쉬고 있을 때: 스크롤로 5분 단위 길이를 고른다. 클릭하면 시작, 5초 동안 손대지 않으면 취소.
    private func pickDuration(by steps: Int) {
        let next = (pickedMinutes ?? 0) + steps * 5
        pickedMinutes = next >= 5 ? min(next, 180) : nil
        pickTimeout?.cancel()
        if pickedMinutes != nil {
            let work = DispatchWorkItem { [weak self] in
                self?.pickedMinutes = nil
                self?.refresh()
            }
            pickTimeout = work
            DispatchQueue.main.asyncAfter(deadline: DispatchTime.now() + 5, execute: work)
        }
        refresh()
    }

    // MARK: - Menu

    private func showMenu() {
        let menu = TimerMenu.build(.menuBar, controller: controller, settings: settings, windows: windows)
        menu.delegate = self
        item.menu = menu
        item.button?.performClick(nil)
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuOpen = true
    }

    func menuDidClose(_ menu: NSMenu) {
        item.menu = nil
        menuOpen = false
        refresh()
    }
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

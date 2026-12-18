import AppKit

/// 제목줄 없는 떠 있는 창. 배경을 끌어서 옮기고, 가장자리로 크기를 바꾼다.
/// 앱을 앞으로 끌어오지 않고도(non-activating) 키 입력을 받는다.
final class FloatingPanel: NSPanel {
    var onHide: (() -> Void)?
    /// 좌우 스크롤(트랙패드 두 손가락)로 쌓인 타이머를 넘긴다.
    var onPage: ((Int) -> Void)?
    /// 사용자가 창을 끌어 옮겼다(다른 창 위에 놓으면 합친다).
    var onMoved: (() -> Void)?
    /// ⌥ 누른 채 끌기: 지금 보이는 타이머만 떼어 새 창으로. 떼었으면 true.
    var onTearOff: ((NSEvent) -> Bool)?
    /// ⌘N: 이 창에 새 타이머 입력
    var onNewTimer: (() -> Void)?

    /// 길게 눌러 카드 들기. 쌓인 타이머가 있을 때만(canLift).
    enum LiftPhase { case began, moved(CGSize), ended }
    var canLift: (() -> Bool)?
    var onLift: ((LiftPhase) -> Void)?
    private var liftTimer: Timer?
    private var liftStart: NSPoint?
    private var lifting = false
    private static let liftDelay: TimeInterval = 0.35
    private static let liftSlop: CGFloat = 6

    /// 휠·트랙패드로 넘기기: 한 번의 쓸기(또는 휠 한 칸)에 한 장만.
    private var pagedThisGesture = false
    private var lastWheelPage = Date.distantPast
    private var lastScrollEvent = Date.distantPast
    private var pageAccumulator: CGFloat = 0
    var onScale: ((CGFloat) -> Void)?
    var onOpacityScroll: ((Double) -> Void)?
    /// 우클릭할 때마다 새로 만든다. AppKit 메뉴라 열려 있는 동안 내용이 바뀌지 않는다.
    var menuProvider: (() -> NSMenu)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 260, height: 110),
                   styleMask: [.borderless, .resizable, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        minSize = NSSize(width: 44, height: 44)
        maxSize = NSSize(width: 1600, height: 700)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        title = String(localized: "The Timer")
        setAccessibilityTitle(String(localized: "The Timer"))
        // 배경을 끌어 옮기면 창 서버가 직접 옮기므로 이동 알림으로 안다.
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: self, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if NSEvent.pressedMouseButtons & 1 == 1 { self?.onMoved?() }
            }
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// ⌘W(메인 메뉴의 "창 닫기"): 앱은 그대로 두고 플로팅 창만 숨긴다.
    /// 제목줄 없는 창은 닫기 버튼이 없어서 기본 performClose는 경고음만 낸다.
    override func performClose(_ sender: Any?) {
        onHide?()
    }

    /// ⌘W 숨기기, ⌘Q 종료, ⌘+/⌘− 크기. 처리했으면 true.
    func handleCommandKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "w":
            onHide?()
        case "n":
            onNewTimer?()
        case "q":
            NSApp.terminate(nil)
        case "=", "+":
            onScale?(1.15)
        case "-":
            onScale?(1 / 1.15)
        default:
            return false
        }
        return true
    }

    /// ⌘+ / ⌘- : 크기 조절
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "=", "+":
                onScale?(1.15)
                return true
            case "-":
                onScale?(1 / 1.15)
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    /// 우클릭(또는 ⌃클릭)은 SwiftUI로 넘기지 않고 여기서 메뉴를 띄운다.
    override func sendEvent(_ event: NSEvent) {
        // 이 창은 앱을 활성화하지 않으므로(non-activating) 메인 메뉴의 단축키(⌘W·⌘Q)가 오지 않는다. 여기서 직접 처리한다.
        if event.type == .keyDown, handleCommandKey(event) { return }
        let isContextClick = event.type == .rightMouseDown
            || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        if isContextClick, let menu = menuProvider?(), let view = contentView {
            NSMenu.popUpContextMenu(menu, with: event, for: view)
            return
        }
        if event.type == .leftMouseDown,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.option),
           onTearOff?(event) == true {
            return
        }
        if event.type == .scrollWheel, handlePaging(event) { return }
        if handleLift(event) { return }
        super.sendEvent(event)
    }

    /// ⌥ + 스크롤: 배경 진하기
    /// 스크롤: 다음·이전 타이머. 트랙패드 좌우(또는 위아래) 쓸기 한 번에 한 장, 마우스 휠은 한 칸에 한 장.
    /// SwiftUI 쪽으로 넘기지 않고 여기서 바로 처리한다(뷰가 이벤트를 먹어 버리는 일이 없게).
    private func handlePaging(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.option) {
            let delta = event.scrollingDeltaY
            if abs(delta) > 0.5 { onOpacityScroll?(delta > 0 ? 0.05 : -0.05) }
            return true
        }
        guard onPage != nil else { return false }
        // 손을 뗀 뒤 관성으로 오는 이벤트는 무시한다(여러 장 넘어가지 않게).
        if event.momentumPhase != [] { return true }
        let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        // 좌우는 손가락을 왼쪽으로 밀면 다음, 위아래는 아래로 내리면 다음.
        var delta = horizontal ? -event.scrollingDeltaX : -event.scrollingDeltaY
        if !horizontal, event.isDirectionInvertedFromDevice { delta = -delta }
        if event.hasPreciseScrollingDeltas {
            // 새 쓸기의 시작: 트랙패드는 began을 알려 주지만, 부드러운 스크롤 마우스는 단계 정보가 없다.
            // 그때는 잠깐(0.25초) 쉬었다가 다시 굴리면 새 스크롤로 본다.
            let now = Date.now
            if event.phase == .began || event.phase == .mayBegin
                || (event.phase == [] && now.timeIntervalSince(lastScrollEvent) > 0.25) {
                pageAccumulator = 0
                pagedThisGesture = false
            }
            lastScrollEvent = now
            // 단계 정보 없이 계속 굴리는 경우에도 꽤 굴렸으면 한 장 더(0.4초 간격).
            if event.phase == [], pagedThisGesture, now.timeIntervalSince(lastWheelPage) > 0.4 {
                pagedThisGesture = false
                pageAccumulator = 0
            }
            guard !pagedThisGesture else { return true }
            pageAccumulator += delta
            if abs(pageAccumulator) >= 24 {
                onPage?(pageAccumulator > 0 ? 1 : -1)
                pagedThisGesture = true
                pageAccumulator = 0
                lastWheelPage = now
            }
        } else if delta != 0, Date.now.timeIntervalSince(lastWheelPage) > 0.12 {
            onPage?(delta > 0 ? 1 : -1)
            lastWheelPage = .now
        }
        return true
    }

    /// 길게 누르면(0.35초, 6pt 안에서) 카드를 든다. 그 뒤 끄는 동안은 창을 옮기지 않고 카드만 움직인다.
    /// 그 전에 6pt 넘게 움직이면 평소처럼 창을 옮긴다. 처리했으면 true(SwiftUI로 넘기지 않음).
    private func handleLift(_ event: NSEvent) -> Bool {
        switch event.type {
        case .leftMouseDown:
            cancelLift()
            guard canLift?() == true, !event.modifierFlags.contains(.option) else { return false }
            liftStart = NSEvent.mouseLocation
            liftTimer = Timer.scheduledTimer(withTimeInterval: Self.liftDelay, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let start = self.liftStart, NSEvent.pressedMouseButtons & 1 == 1 else { return }
                    let mouse = NSEvent.mouseLocation
                    guard hypot(mouse.x - start.x, mouse.y - start.y) <= Self.liftSlop else { return }
                    self.lifting = true
                    self.onLift?(.began)
                }
            }
            return false
        case .leftMouseDragged:
            guard let start = liftStart else { return false }
            let mouse = NSEvent.mouseLocation
            if lifting {
                onLift?(.moved(CGSize(width: mouse.x - start.x, height: start.y - mouse.y)))
                return true
            }
            if hypot(mouse.x - start.x, mouse.y - start.y) <= Self.liftSlop {
                return true   // 아직 길게 누르는 중일 수 있다: 창을 움직이지 않는다
            }
            cancelLift()      // 바로 끌었다: 평소처럼 창 이동
            return false
        case .leftMouseUp:
            let wasLifting = lifting
            cancelLift()
            if wasLifting { onLift?(.ended) }
            return false
        default:
            return false
        }
    }

    private func cancelLift() {
        liftTimer?.invalidate()
        liftTimer = nil
        liftStart = nil
        lifting = false
    }

    override func setFrameOrigin(_ point: NSPoint) {
        super.setFrameOrigin(point)
        if NSEvent.pressedMouseButtons & 1 == 1 { onMoved?() }
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        let moved = frameRect.size == frame.size && frameRect.origin != frame.origin
        super.setFrame(frameRect, display: flag)
        if moved, NSEvent.pressedMouseButtons & 1 == 1 { onMoved?() }
    }

    /// 저장된 위치가 지금 연결된 어느 화면에도 걸치지 않으면(모니터를 뺐을 때 등) 주 화면 가운데로 옮긴다. (이전 앱의 B11)
    func ensureOnScreen() {
        let visible = NSScreen.screens.contains { $0.visibleFrame.intersection(frame).width >= 40 &&
                                                  $0.visibleFrame.intersection(frame).height >= 30 }
        guard !visible, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2))
    }
}

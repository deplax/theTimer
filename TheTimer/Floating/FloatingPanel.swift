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
        super.sendEvent(event)
    }

    /// ⌥ + 스크롤: 불투명도 조절
    /// 스크롤: 다음·이전 타이머 (트랙패드 좌우, 마우스 휠 위아래 — 휠을 내리면 다음)
    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.option) {
            let delta = event.scrollingDeltaY
            guard abs(delta) > 0.5 else { return }
            onOpacityScroll?(delta > 0 ? 0.05 : -0.05)
            return
        }
        if event.phase == .began || event.phase == .mayBegin { pageAccumulator = 0 }
        let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        // 좌우는 손가락을 오른쪽으로 밀면 이전, 위아래는 아래로 내리면 다음.
        var delta = horizontal ? -event.scrollingDeltaX : -event.scrollingDeltaY
        if !horizontal, event.isDirectionInvertedFromDevice { delta = -delta }
        guard delta != 0 else { return }
        pageAccumulator += delta
        let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 60 : 1
        if abs(pageAccumulator) >= threshold {
            onPage?(pageAccumulator > 0 ? 1 : -1)
            pageAccumulator = 0
        }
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

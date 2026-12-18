import AppKit

/// 제목줄 없는 떠 있는 창. 배경을 끌어서 옮기고, 가장자리로 크기를 바꾼다.
/// 앱을 앞으로 끌어오지 않고도(non-activating) 키 입력을 받는다.
final class FloatingPanel: NSPanel {
    var onHide: (() -> Void)?
    var onSettings: (() -> Void)?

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
        minSize = NSSize(width: 110, height: 48)
        maxSize = NSSize(width: 1600, height: 700)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        title = String(localized: "The Timer")
        setAccessibilityTitle(String(localized: "The Timer"))
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// 메뉴바 앱이라 메인 메뉴가 없으므로 ⌘W, ⌘,, ⌘Q를 직접 처리한다.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers {
        case "w":
            onHide?()
            return true
        case ",":
            onSettings?()
            return true
        case "q":
            NSApp.terminate(nil)
            return true
        default:
            return super.performKeyEquivalent(with: event)
        }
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

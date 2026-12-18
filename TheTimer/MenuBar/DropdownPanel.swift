import AppKit

/// 메뉴바 항목 바로 아래에 붙어 뜨는 입력 패널. NSPopover 대신 쓴다.
/// - 메뉴바에서 몇 pt 아래에 바로 붙는다 (팝오버는 화살표·여백 때문에 멀게 뜬다)
/// - 테마의 유리 배경을 그대로 쓴다
/// - 다른 앱을 앞으로 끌어오지 않고 키 입력을 받는다
/// - 다른 곳을 누르거나 Esc를 누르면 닫힌다
final class DropdownPanel: NSPanel {
    /// 내용 높이가 바뀌어도 위쪽 가장자리를 이 y(화면 좌표)에 고정한다.
    var anchorTop: CGFloat?
    var onDismiss: (() -> Void)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        var rect = frameRect
        if let anchorTop { rect.origin.y = anchorTop - rect.height }
        super.setFrame(rect, display: flag)
    }

    override func resignKey() {
        super.resignKey()
        dismiss()
    }

    override func cancelOperation(_ sender: Any?) {
        dismiss()
    }

    /// ⌘W: 패널만 닫는다.
    override func performClose(_ sender: Any?) {
        dismiss()
    }

    func dismiss() {
        guard isVisible else { return }
        orderOut(nil)
        onDismiss?()
    }
}

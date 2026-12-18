import AppKit
import SwiftUI
import TimerCore

/// 발표 모드: 화면 하나를 타이머로 가득 채운다. 보조 모니터·발표용. Esc로 닫고 Space로 멈춘다.
final class PresentationWindow: NSWindow {
    var onClose: (() -> Void)?
    private let controller: TimerController
    private let timerID: UUID?

    init(controller: TimerController, settings: AppSettings, timerID: UUID?, screen: NSScreen) {
        self.controller = controller
        self.timerID = timerID
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = .statusBar
        collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces]
        isReleasedWhenClosed = false
        backgroundColor = .black
        contentView = NSHostingView(rootView: PresentationView(controller: controller, settings: settings, timerID: timerID,
                                                               close: { [weak self] in self?.close() }))
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { close() }

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " " {
            controller.togglePause(timerID)
        } else {
            super.keyDown(with: event)
        }
    }

    override func close() {
        super.close()
        onClose?()
        onClose = nil
    }
}

private struct PresentationView: View {
    let controller: TimerController
    let settings: AppSettings
    let timerID: UUID?
    let close: () -> Void
    @State private var hovering = false

    var body: some View {
        GeometryReader { geo in
            let item = controller.item(timerID)
            let p = TimerPresentation(item: item, controller: controller, settings: settings)
            let height = min(geo.size.height * 0.55, geo.size.width * 0.3)
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: height * 0.08) {
                    if let label = [p.name, p.stepLabel].compactMap({ $0 }).joined(separator: " · ").nilIfEmpty {
                        Text(label)
                            .font(.system(size: height * 0.12, weight: .light))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    TimerVisual(presentation: p, settings: settings,
                                size: CGSize(width: geo.size.width * 0.9, height: height), cornerRadius: 0,
                                fractionAt: { date in
                                    guard let s = controller.session(timerID), s.total > 0, !s.isStopwatch else { return 1 }
                                    return s.remaining(at: date) / s.total
                                })
                        .frame(width: geo.size.width * 0.9, height: height)
                }
                if hovering {
                    VStack {
                        HStack {
                            Spacer()
                            Button(action: close) {
                                Image(systemName: "xmark").frame(width: 28, height: 28)
                            }
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .help(Text("Exit Presentation Mode (Esc)"))
                        }
                        Spacer()
                    }
                    .padding(24)
                }
            }
            .environment(\.colorScheme, .dark)
        }
        .onHover { hovering = $0 }
        .onChange(of: controller.item(timerID) == nil) { _, gone in if gone { close() } }
    }
}

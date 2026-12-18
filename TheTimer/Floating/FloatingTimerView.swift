import SwiftUI
import TimerCore

/// 플로팅 창 바깥(AppKit 메뉴 등)에서 창 안의 화면 상태를 건드릴 때 쓴다.
@Observable
final class FloatingUIState {
    /// 늘어날 때마다 입력 모드를 연다. (우클릭 메뉴의 "새 타이머…")
    var inputRequests = 0
    /// 불투명도 슬라이더가 열려 있는 동안에는 마우스가 창을 벗어나도 버튼을 숨기지 않는다.
    var showingOpacity = false
    /// 이 창을 끌고 있다: 살짝 투명하게.
    var isDragging = false
    /// 다른 창이 이 창 위에 있다: 놓으면 들어올 타이머 수(0이면 아님).
    var dropPreview = 0
    /// 타이머가 합쳐 들어올 때마다 늘어난다: 한 번 톡 튄다.
    var mergePulse = 0
}

/// 유리 위에 타이머 하나. 여러 개면 카드처럼 쌓여 좌우로 넘긴다.
/// 마우스를 올리면 작은 버튼이 나타나고, 숫자를 치면 바로 입력 모드가 된다.
struct FloatingTimerView: View {
    let controller: TimerController
    let settings: AppSettings
    let windows: WindowCoordinator
    let group: FloatingGroup

    #if DEBUG
    @State private var hovering = ProcessInfo.processInfo.environment["THETIMER_FORCE_HOVER"] == "1"
    #else
    @State private var hovering = false
    #endif
    @State private var inputMode = false
    @State private var text = ""
    @State private var shake = 0
    @State private var pageDirection = 1
    /// ⌥를 누른 채 마우스를 올렸다: 떼어 낼 수 있음을 보여 준다.
    @State private var optionHover = false
    @State private var flagsMonitor: Any?
    @FocusState private var focus: Field?

    private enum Field { case surface, input }
    private var ui: FloatingUIState { group.ui }
    private var item: TimerItem? { controller.item(group.currentID) }

    private var peeking: Bool { optionHover && group.timerIDs.count > 1 && !inputMode }

    var body: some View {
        GeometryReader { geo in
            let radius = min(geo.size.height * 0.32, 30)
            let inset = min(8, geo.size.height * 0.07)
            ZStack {
                // 쌓인 다음 카드: ⌥를 누르면 앞 카드가 들려 뒤 카드가 비친다.
                if peeking {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Color.primary.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
                        .scaleEffect(1 - inset * 1.6 / max(geo.size.height, 1), anchor: .bottomTrailing)
                        .transition(.opacity)
                }
                // 앞 카드는 줄여서(잘리지 않게) 왼쪽 위로 들어 올린다.
                card(geo: geo, radius: radius)
                    .scaleEffect(peeking ? 1 - inset * 1.6 / max(geo.size.height, 1) : 1, anchor: .topLeading)
                    .shadow(color: .black.opacity(peeking ? 0.3 : 0), radius: 6, y: 2)
            }
            .animation(.snappy(duration: 0.2), value: peeking)
        }
        .opacity(ui.isDragging ? 0.82 : 1)
        .animation(.easeOut(duration: 0.15), value: ui.isDragging)
        .keyframeAnimator(initialValue: 1.0, trigger: ui.mergePulse) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            SpringKeyframe(1.05, duration: 0.14)
            SpringKeyframe(1.0, duration: 0.3)
        }
        .pointerStyle(peeking ? .grabIdle : nil)
        .onContinuousHover { phase in
            if case .active = phase {
                optionHover = NSEvent.modifierFlags.contains(.option)
            } else {
                optionHover = false
            }
        }
        .onAppear {
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                if hovering { optionHover = event.modifierFlags.contains(.option) }
                return event
            }
        }
        .onDisappear {
            if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
            flagsMonitor = nil
        }
        .gesture(WindowDragGesture())
        .onTapGesture(count: 1) { tapped() }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .focusable()
        .focusEffectDisabled()
        .focused($focus, equals: .surface)
        .onKeyPress(phases: .down, action: keyPressed)
        .onAppear { focus = .surface }
        .onChange(of: ui.inputRequests) { beginInput("") }
        .onChange(of: group.currentID) { old, new in
            let ids = group.timerIDs
            let from = old.flatMap { ids.firstIndex(of: $0) } ?? 0
            let to = new.flatMap { ids.firstIndex(of: $0) } ?? 0
            pageDirection = to >= from ? 1 : -1
        }
        .animation(.snappy(duration: 0.28), value: group.currentID)
    }

    /// 앞 카드: 그림·글자·버튼과 유리 바탕.
    private func card(geo: GeometryProxy, radius: CGFloat) -> some View {
            ZStack {
                if inputMode {
                    input(height: geo.size.height)
                } else {
                    visual(size: geo.size, radius: radius)
                        .id(group.currentID)
                        .transition(.push(from: pageDirection > 0 ? .trailing : .leading))
                    labels(height: geo.size.height)
                    if group.timerIDs.count + ui.dropPreview > 1 { pageDots(height: geo.size.height) }
                }
                if (hovering || ui.showingOpacity) && !inputMode {
                    windowControls(height: geo.size.height)
                        .transition(.opacity)
                    if group.timerIDs.count > 1 {
                        pageArrows(height: geo.size.height)
                            .transition(.opacity)
                    }
                    hoverControls(height: geo.size.height)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .themedBackground(settings.theme, cornerRadius: radius)
            // 다른 창을 이 위로 끌어 왔다: 놓으면 합쳐진다는 테두리
            .overlay {
                if ui.dropPreview > 0 {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color(nsColor: settings.accent.nsColor), lineWidth: max(2, geo.size.height * 0.025))
                        .shadow(color: Color(nsColor: settings.accent.nsColor).opacity(0.6), radius: 6)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: ui.dropPreview)
            .overlay { ResizeHandles { windows.resize(group, from: $0) } }
    }

    // MARK: Parts

    @ViewBuilder
    private func visual(size: CGSize, radius: CGFloat) -> some View {
        let fractionAt: (Date) -> Double = { [controller, group] date in
            guard let session = controller.session(group.currentID), session.total > 0, !session.isStopwatch else { return 1 }
            return session.remaining(at: date) / session.total
        }
        let base = TimerPresentation(item: item, controller: controller, settings: settings)
        if base.isFast {
            // 밀리초: 화면 주사율에 맞춰 그린다(이 창이 보일 때만).
            TimelineView(.animation) { context in
                TimerVisual(presentation: TimerPresentation(item: item, controller: controller, settings: settings,
                                                            now: context.date),
                            settings: settings, size: size, cornerRadius: radius, fractionAt: fractionAt)
            }
        } else {
            TimerVisual(presentation: base, settings: settings, size: size, cornerRadius: radius, fractionAt: fractionAt)
        }
    }

    /// 이름과 단계(루틴·반복)를 왼쪽 위에 작게. 숫자를 가리지 않는다.
    @ViewBuilder
    private func labels(height: CGFloat) -> some View {
        let p = TimerPresentation(item: item, controller: controller, settings: settings)
        let parts = [p.name, p.stepLabel, p.lapCount > 0 ? String(localized: "Laps \(p.lapCount)") : nil].compactMap { $0 }
        if !parts.isEmpty, height >= 64 {
            VStack {
                HStack {
                    Text(parts.joined(separator: " · "))
                        .font(.system(size: max(9, height * 0.095), weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .shadow(color: settings.theme == .digitsOnly ? .black.opacity(0.6) : .clear, radius: 2)
                    Spacer(minLength: 0)
                }
                Spacer()
            }
            .padding(.horizontal, height * 0.14)
            .padding(.top, height * 0.07)
            .allowsHitTesting(false)
        }
    }

    /// 쌓인 타이머 수만큼의 점. 누르면 그 타이머로. 점은 작아도 누르는 영역은 넉넉하게.
    private func pageDots(height: CGFloat) -> some View {
        let dot = max(4, min(7, height * 0.05))
        let hit = max(14, dot * 2.6)
        return VStack {
            Spacer()
            HStack(spacing: 0) {
                ForEach(group.timerIDs, id: \.self) { id in
                    Circle()
                        .fill(Color.primary.opacity(id == group.currentID ? 0.75 : 0.22))
                        .frame(width: dot, height: dot)
                        .frame(width: hit, height: hit)
                        .contentShape(Rectangle())
                        .onTapGesture { windows.select(id, in: group) }
                        .transition(.scale.combined(with: .opacity))
                }
                // 놓으면 들어올 자리: 빈 점
                ForEach(0..<ui.dropPreview, id: \.self) { _ in
                    Circle()
                        .strokeBorder(Color(nsColor: settings.accent.nsColor), lineWidth: 1.2)
                        .frame(width: dot + 1, height: dot + 1)
                        .frame(width: hit, height: hit)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.22), value: group.timerIDs)
            .animation(.snappy(duration: 0.22), value: ui.dropPreview)
            .padding(.bottom, max(0, height * 0.04 - (hit - dot) / 2))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Timer \((group.currentID.flatMap { group.timerIDs.firstIndex(of: $0) } ?? 0) + 1) of \(group.timerIDs.count)"))
        .accessibilityAdjustableAction { direction in
            windows.page(group, by: direction == .increment ? 1 : -1)
        }
    }

    private func input(height: CGFloat) -> some View {
        TextField("25 min", text: $text)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.center)
            .font(.system(size: max(14, height * 0.34), weight: settings.digitWeight.weight,
                          design: settings.digitFont.design))
            .focused($focus, equals: .input)
            .padding(.horizontal, height * 0.2)
            .modifier(Shake(amount: shake))
            .onSubmit(submit)
            .onKeyPress(.escape) {
                endInput()
                return .handled
            }
            .onChange(of: focus) { _, new in
                if new != .input && inputMode && text.isEmpty { endInput() }
            }
    }

    private func hoverControls(height: CGFloat) -> some View {
        let size = max(18, min(28, height * 0.2))
        let session = item?.session
        return VStack {
            Spacer()
            HStack(spacing: 6) {
                Spacer()
                if let session {
                    if session.isStopwatch && session.isRunning {
                        glassButton("flag", size: size, label: "Lap") { controller.lap(item?.id) }
                    }
                    if session.plan != nil && !session.isFinished {
                        glassButton("forward.end", size: size, label: "Skip Step") { controller.skipStep(item?.id) }
                    }
                    if !session.isFinished {
                        glassButton(session.isPaused ? "play.fill" : "pause.fill", size: size,
                                    label: session.isPaused ? "Resume" : "Pause") { controller.togglePause(item?.id) }
                    } else {
                        glassButton("arrow.counterclockwise", size: size, label: "Restart") { controller.restart(item?.id) }
                    }
                    glassButton("xmark", size: size, label: "Stop") { controller.stop(item?.id) }
                } else {
                    glassButton("plus", size: size, label: "New Timer") { beginInput("") }
                }
            }
            .padding(height * 0.08)
        }
    }

    /// 좌우 가장자리의 ‹ ›. 쌓인 타이머가 있을 때 마우스를 올리면 보인다.
    private func pageArrows(height: CGFloat) -> some View {
        let size = max(18, min(26, height * 0.18))
        return HStack {
            glassButton("chevron.left", size: size, label: "Previous Timer") { windows.page(group, by: -1) }
            Spacer()
            glassButton("chevron.right", size: size, label: "Next Timer") { windows.page(group, by: 1) }
        }
        .padding(.horizontal, max(4, height * 0.06))
    }

    /// 위쪽 오른쪽: 새 타이머, 분리, 불투명도, 항상 위에. 마우스를 올렸을 때만 보인다.
    private func windowControls(height: CGFloat) -> some View {
        let size = max(18, min(26, height * 0.18))
        return VStack {
            HStack(spacing: 6) {
                Spacer()
                if item != nil {
                    glassButton("plus", size: size, label: "New Timer") { beginInput("") }
                }
                if group.timerIDs.count > 1 {
                    glassButton("rectangle.on.rectangle", size: size,
                                label: "Move to New Window (or ⌥-drag)") { windows.detachCurrent(group) }
                }
                OpacityButton(settings: settings, ui: ui, size: size)
                glassButton(settings.alwaysOnTop ? "pin.fill" : "pin.slash", size: size,
                            label: settings.alwaysOnTop ? "Keep on Top: On" : "Keep on Top: Off") {
                    settings.alwaysOnTop.toggle()
                }
            }
            .padding(height * 0.08)
            Spacer()
        }
    }

    /// 아이콘은 강조색 없이 무채색. 켜짐/꺼짐은 채워진 아이콘으로 구분한다.
    private func glassButton(_ symbol: String, size: CGFloat, label: LocalizedStringKey,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: size, height: size)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help(Text(label))
        .accessibilityLabel(Text(label))
    }

    // MARK: Actions

    private func tapped() {
        windows.touched(group)
        if let id = item?.id, controller.alarming.contains(id) {
            controller.acknowledge(id)
        } else if item == nil {
            beginInput("")
        }
    }

    private func keyPressed(_ press: KeyPress) -> KeyPress.Result {
        guard !inputMode else { return .ignored }
        windows.touched(group)
        if let id = item?.id, controller.alarming.contains(id),
           press.key == .return || press.key == .escape || press.key == .space {
            controller.acknowledge(id)
            return .handled
        }
        switch press.key {
        case .space:
            controller.togglePause(item?.id)
            return .handled
        case .return:
            beginInput("")
            return .handled
        case .leftArrow:
            windows.page(group, by: -1)
            return .handled
        case .rightArrow:
            windows.page(group, by: 1)
            return .handled
        default:
            break
        }
        if press.characters == "l", item?.session?.isStopwatch == true {
            controller.lap(item?.id)
            return .handled
        }
        // 숫자·부호·글자를 치면 그 글자로 입력을 시작한다.
        let chars = press.characters
        guard press.modifiers.isDisjoint(with: [.command, .control]),
              let first = chars.unicodeScalars.first,
              CharacterSet.alphanumerics.contains(first) || "+-:/".unicodeScalars.contains(first)
        else { return .ignored }
        beginInput(chars)
        return .handled
    }

    private func beginInput(_ initial: String) {
        text = initial
        withAnimation(.snappy(duration: 0.18)) { inputMode = true }
        Task { @MainActor in focus = .input }
    }

    private func endInput() {
        text = ""
        withAnimation(.snappy(duration: 0.18)) { inputMode = false }
        focus = .surface
    }

    private func submit() {
        if text.trimmingCharacters(in: .whitespaces).isEmpty {
            endInput()
        } else if windows.submit(text, in: group) {
            endInput()
        } else {
            withAnimation(.default) { shake += 1 }
        }
    }
}

/// 불투명도 버튼. 누르면 작은 슬라이더가 뜬다. ⌥ + 스크롤로도 바꿀 수 있다.
private struct OpacityButton: View {
    @Bindable var settings: AppSettings
    @Bindable var ui: FloatingUIState
    let size: CGFloat

    var body: some View {
        Button { ui.showingOpacity.toggle() } label: {
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: size * 0.45, weight: .semibold))
                .frame(width: size, height: size)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help(Text("Opacity"))
        .accessibilityLabel(Text("Opacity"))
        .popover(isPresented: $ui.showingOpacity, arrowEdge: .bottom) {
            HStack(spacing: 8) {
                Image(systemName: "circle.dotted").foregroundStyle(.secondary)
                Slider(value: $settings.windowOpacity, in: 0.2...1)
                    .frame(width: 140)
                    .accessibilityLabel(Text("Opacity"))
                Image(systemName: "circle.fill").foregroundStyle(.secondary)
            }
            .padding(12)
        }
    }
}

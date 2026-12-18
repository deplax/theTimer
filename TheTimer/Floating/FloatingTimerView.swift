import SwiftUI
import TimerCore

/// 플로팅 창 바깥(AppKit 메뉴 등)에서 창 안의 화면 상태를 건드릴 때 쓴다.
@Observable
final class FloatingUIState {
    /// 늘어날 때마다 입력 모드를 연다. (우클릭 메뉴의 "새 타이머…")
    var inputRequests = 0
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
    /// 길게 눌러 카드를 들었다. 끌면 고무줄처럼 늘어나다 떨어져 나간다.
    @State private var lifted = false
    @State private var liftOffset: CGSize = .zero
    @State private var tornOff = false
    /// 점을 끌어 떼는 중인 타이머
    @State private var draggingDot: UUID?

    /// 이만큼 끌면 떨어져 나간다(포인트).
    private static let tearDistance: CGFloat = 70
    @FocusState private var focus: Field?

    private enum Field { case surface, input }
    private var ui: FloatingUIState { group.ui }
    private var item: TimerItem? { controller.item(group.currentID) }

    private var peeking: Bool { (optionHover || lifted) && group.timerIDs.count > 1 && !inputMode }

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
                    .shadow(color: .black.opacity(peeking ? 0.3 : 0), radius: lifted ? 10 : 6, y: lifted ? 4 : 2)
                    // 든 카드는 끄는 쪽으로 따라오되 고무줄처럼 덜 움직이고 살짝 기운다.
                    .offset(liftOffset)
                    .rotationEffect(.degrees(Double(liftOffset.width) * 0.04))
            }
            .animation(.snappy(duration: 0.2), value: peeking)
            .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.7), value: liftOffset)
        }
        .highPriorityGesture(liftGesture, including: group.timerIDs.count > 1 && !inputMode ? .all : .subviews)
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

    /// 길게 누른 뒤 끌기: 카드를 들어 떼어 낸다. 바로 끌면 이 제스처는 실패하고 창이 움직인다.
    private var liftGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.35, maximumDistance: 6)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard case .second(true, let drag) = value, !tornOff else { return }
                if !lifted {
                    lifted = true
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                guard let drag else { return }
                let t = drag.translation
                let distance = hypot(t.width, t.height)
                if distance > Self.tearDistance {
                    tearCurrentOff(translation: t)
                } else {
                    // 고무줄: 멀어질수록 덜 따라온다.
                    let pull = 0.5 - distance / Self.tearDistance * 0.2
                    liftOffset = CGSize(width: t.width * pull, height: t.height * pull)
                }
            }
            .onEnded { _ in
                lifted = false
                liftOffset = .zero
                tornOff = false
            }
    }

    private func tearCurrentOff(translation t: CGSize) {
        guard let id = group.currentID, let frame = windows.frame(of: group) else { return }
        tornOff = true
        lifted = false
        liftOffset = .zero
        let newFrame = frame.offsetBy(dx: t.width, dy: -t.height)
        guard let panel = windows.tearOff(group, id: id, frame: newFrame) else { return }
        let mouse = NSEvent.mouseLocation
        windows.follow(panel, offset: NSPoint(x: mouse.x - newFrame.minX, y: mouse.y - newFrame.minY))
    }

    /// 점을 창 밖으로 끌면 그 타이머가 마우스 아래 새 창으로 떨어진다(브라우저 탭 떼기처럼).
    private func dotDrag(_ id: UUID) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                guard draggingDot != id else { return }
                guard hypot(value.translation.width, value.translation.height) > 24,
                      let frame = windows.frame(of: group) else { return }
                draggingDot = id
                let mouse = NSEvent.mouseLocation
                let newFrame = NSRect(x: mouse.x - frame.width / 2, y: mouse.y - frame.height / 2,
                                      width: frame.width, height: frame.height)
                if let panel = windows.tearOff(group, id: id, frame: newFrame) {
                    windows.follow(panel, offset: NSPoint(x: frame.width / 2, y: frame.height / 2))
                }
            }
            .onEnded { _ in draggingDot = nil }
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
                    // 마우스를 올리면 점 자리에 조작 캡슐이 뜬다.
                    if group.timerIDs.count + ui.dropPreview > 1 && (!hovering || ui.dropPreview > 0) {
                        pageDots(height: geo.size.height)
                            .transition(.opacity)
                    }
                }
                if hovering && !inputMode && ui.dropPreview == 0 && !ui.isDragging {
                    controlBar(size: geo.size)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .themedBackground(settings.theme, cornerRadius: radius, strength: settings.backgroundStrength)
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
                        .shadow(color: settings.digitsNeedShadow ? .black.opacity(0.6) : .clear, radius: 2)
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
                        .highPriorityGesture(dotDrag(id))
                        .help(Text("Drag out to a new window"))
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

    /// 조작 캡슐 하나: ‹ · 랩 · 다음 단계 · 재생/일시정지 · 정지 · ⋯ · ›
    /// 창이 좁으면 덜 중요한 것부터 뺀다(재생/일시정지와 ⋯는 늘 남는다).
    private func controlBar(size: CGSize) -> some View {
        let s = max(16, min(26, size.height * 0.22))
        let session = item?.session
        let stacked = group.timerIDs.count > 1
        // (표시 순서, 남길 우선순위, 버튼)
        var entries: [(order: Int, priority: Int, button: BarButton)] = []
        if let session {
            if session.isStopwatch && session.isRunning {
                entries.append((2, 5, BarButton("flag", "Lap") { controller.lap(item?.id) }))
            }
            if session.plan != nil && !session.isFinished {
                entries.append((3, 4, BarButton("forward.end", "Skip Step") { controller.skipStep(item?.id) }))
            }
            if session.isFinished {
                entries.append((4, 0, BarButton("arrow.counterclockwise", "Restart") { controller.restart(item?.id) }))
            } else {
                entries.append((4, 0, BarButton(session.isPaused ? "play.fill" : "pause.fill",
                                                session.isPaused ? "Resume" : "Pause") { controller.togglePause(item?.id) }))
            }
            entries.append((5, 3, BarButton("stop.fill", "Stop") { controller.stop(item?.id) }))
        } else {
            entries.append((4, 0, BarButton("plus", "New Timer") { beginInput("") }))
        }
        entries.append((8, 1, BarButton("ellipsis", "More") { windows.showMenu(group) }))
        // 쌓여 있으면 왼쪽에 넘기기 묶음: ‹ 점 › (점은 끌어서 떼어 낼 수 있다)
        let dotHit = max(12, s * 0.6)
        let pagerWidth = stacked ? s * 2 + CGFloat(group.timerIDs.count) * dotHit + 8 : 0
        var room = size.width - 24
        let showPager = stacked && room - pagerWidth >= (s + 4) * 2
        if showPager { room -= pagerWidth }
        let fits = max(2, Int(room / (s + 4)))
        let kept = entries.sorted { $0.priority < $1.priority }.prefix(fits).sorted { $0.order < $1.order }
        return VStack {
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                if showPager {
                    BarButtonView(button: BarButton("chevron.left", "Previous Timer") { windows.page(group, by: -1) }, size: s)
                    HStack(spacing: 0) {
                        ForEach(group.timerIDs, id: \.self) { id in
                            Circle()
                                .fill(Color.primary.opacity(id == group.currentID ? 0.8 : 0.25))
                                .frame(width: max(4, s * 0.22), height: max(4, s * 0.22))
                                .frame(width: dotHit, height: s)
                                .contentShape(Rectangle())
                                .onTapGesture { windows.select(id, in: group) }
                                .highPriorityGesture(dotDrag(id))
                                .help(Text("Drag out to a new window"))
                        }
                    }
                    BarButtonView(button: BarButton("chevron.right", "Next Timer") { windows.page(group, by: 1) }, size: s)
                    Divider().frame(height: s * 0.6).padding(.horizontal, 2)
                }
                ForEach(kept, id: \.button.symbol) { entry in
                    BarButtonView(button: entry.button, size: s)
                }
            }
            .padding(3)
            .glassEffect(.regular, in: Capsule())
            .padding(.bottom, max(3, size.height * 0.05))
        }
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

/// 조작 캡슐의 버튼 하나.
private struct BarButton {
    let symbol: String
    let label: LocalizedStringKey
    let action: () -> Void
    init(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }
}

private struct BarButtonView: View {
    let button: BarButton
    let size: CGFloat
    @State private var hovering = false

    var body: some View {
        Button(action: button.action) {
            Image(systemName: button.symbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.primary.opacity(hovering ? 0.12 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(Text(button.label))
        .accessibilityLabel(Text(button.label))
    }
}

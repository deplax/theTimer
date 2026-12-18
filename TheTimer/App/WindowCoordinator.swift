import AppKit
import SwiftUI
import TimerCore

/// 플로팅 창 하나. 타이머 여러 개를 카드처럼 쌓아 두고 좌우로 넘긴다.
@Observable
final class FloatingGroup: Identifiable {
    let id: UUID
    var timerIDs: [UUID]
    var currentID: UUID?
    let ui = FloatingUIState()
    @ObservationIgnored var panel: FloatingPanel?

    init(id: UUID = UUID(), timerIDs: [UUID] = [], currentID: UUID? = nil) {
        self.id = id
        self.timerIDs = timerIDs
        self.currentID = currentID
    }

    var frameName: String { "TheTimerFloating-\(id.uuidString)" }

    struct Saved: Codable {
        var id: UUID
        var timerIDs: [UUID]
        var currentID: UUID?
    }
}

/// 플로팅 창들과 설정·통계·발표 창을 관리한다.
final class WindowCoordinator {
    private let controller: TimerController
    private let settings: AppSettings
    private(set) var groups: [FloatingGroup] = []
    private var settingsWindow: NSWindow?
    private var statsWindow: NSWindow?
    private var presentation: PresentationWindow?
    /// 마지막으로 만진 창. 메뉴바에서 만든 타이머는 여기에 쌓인다.
    private var activeGroupID: UUID?
    /// 창에서 입력해 만든 타이머가 들어갈 창
    private var pendingPlacement: [UUID: UUID] = [:]
    private var movedPanel: FloatingPanel? {
        didSet { if movedPanel != nil { watchMouseRelease() } }
    }
    private var releaseTimer: Timer?

    /// 창 서버가 창을 끄는 동안에는 mouseUp 이벤트가 앱에 오지 않을 수 있어, 버튼이 놓였는지 직접 살핀다.
    private func watchMouseRelease() {
        guard releaseTimer == nil else { return }
        releaseTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
                self?.releaseTimer?.invalidate()
                self?.releaseTimer = nil
                self?.dragEnded()
            }
        }
    }
    private var mouseUpMonitor: Any?
    private static let groupsKey = "floatingGroups.v1"

    init(controller: TimerController, settings: AppSettings) {
        self.controller = controller
        self.settings = settings
        let saved = AppDefaults.store.data(forKey: Self.groupsKey)
            .flatMap { try? JSONDecoder().decode([FloatingGroup.Saved].self, from: $0) } ?? []
        groups = saved.map { FloatingGroup(id: $0.id, timerIDs: $0.timerIDs, currentID: $0.currentID) }
        observeForever { [weak self] in self?.reconcile() }
        observeForever { [weak self] in self?.styleChanged() }
        observeForever { [weak self] in self?.growIfNeeded() }
        mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            self?.dragEnded()
            return event
        }
    }

    // MARK: - Groups

    /// 타이머 목록·설정이 바뀔 때마다 창 구성을 맞춘다.
    private func reconcile() {
        let ids = controller.items.map(\.id)
        let alive = Set(ids)
        let show = settings.showFloatingWindow && !settings.focusFilterHideFloating
        let onTop = settings.alwaysOnTop
        let background = settings.backgroundStrength
        let theme = settings.theme
        let placement = settings.newTimerPlacement

        var changed = false
        // 없어진 타이머 빼기
        for group in groups where group.timerIDs.contains(where: { !alive.contains($0) }) {
            group.timerIDs.removeAll { !alive.contains($0) }
            changed = true
        }
        // 새 타이머 넣기
        let placed = Set(groups.flatMap(\.timerIDs))
        for id in ids where !placed.contains(id) {
            if let target = pendingPlacement.removeValue(forKey: id).flatMap(group) {
                target.timerIDs.append(id)
                target.currentID = id
            } else if placement == .window, let first = groups.first, !first.timerIDs.isEmpty || groups.count > 1 {
                if let empty = groups.first(where: { $0.timerIDs.isEmpty }) {
                    empty.timerIDs = [id]
                    empty.currentID = id
                } else {
                    let g = FloatingGroup(timerIDs: [id], currentID: id)
                    groups.append(g)
                    cascade(g, from: first)
                }
            } else {
                let target = group(activeGroupID) ?? groups.first ?? {
                    let g = FloatingGroup()
                    groups.append(g)
                    return g
                }()
                target.timerIDs.append(id)
                target.currentID = id
            }
            changed = true
        }
        // 빈 창 정리: 하나는 남긴다(빈 창에서 새 타이머를 만든다).
        if groups.isEmpty {
            groups = [FloatingGroup()]
            changed = true
        }
        while groups.count > 1, let empty = groups.firstIndex(where: { $0.timerIDs.isEmpty }) {
            close(groups[empty])
            groups.remove(at: empty)
            changed = true
        }
        for group in groups where group.currentID.map({ !group.timerIDs.contains($0) }) ?? !group.timerIDs.isEmpty {
            group.currentID = group.timerIDs.last
            changed = true
        }
        if changed { save() }

        for group in groups {
            if show {
                let panel = group.panel ?? makePanel(group)
                panel.level = onTop ? .floating : .normal
                // 투명도는 창 전체가 아니라 배경에만 건다(숫자는 늘 또렷하게).
                panel.alphaValue = 1
                // 바탕이 거의 없으면 창 그림자가 숫자 모양을 따라 번지므로 끈다(숫자 자체에 그림자가 있다).
                panel.hasShadow = theme.isGlass || background >= 0.3
                panel.invalidateShadow()
                if !panel.isVisible {
                    panel.ensureOnScreen()
                    panel.orderFrontRegardless()
                }
            } else if let panel = group.panel, panel.isVisible {
                if !AppDefaults.isSnapshotMode { panel.saveFrame(usingName: group.frameName) }
                panel.orderOut(nil)
            }
        }
    }

    private func group(_ id: UUID?) -> FloatingGroup? {
        groups.first { $0.id == id }
    }

    func group(containing timer: UUID) -> FloatingGroup? {
        groups.first { $0.timerIDs.contains(timer) }
    }

    private func save() {
        guard !AppDefaults.isSnapshotMode else { return }
        let saved = groups.map { FloatingGroup.Saved(id: $0.id, timerIDs: $0.timerIDs, currentID: $0.currentID) }
        AppDefaults.store.set(try? JSONEncoder().encode(saved), forKey: Self.groupsKey)
    }

    private func close(_ group: FloatingGroup) {
        guard let panel = group.panel else { return }
        if !AppDefaults.isSnapshotMode { panel.saveFrame(usingName: group.frameName) }
        panel.orderOut(nil)
        group.panel = nil
    }

    private func cascade(_ group: FloatingGroup, from other: FloatingGroup) {
        let panel = makePanel(group)
        if let base = other.panel?.frame {
            panel.setFrame(base.offsetBy(dx: 24, dy: -(base.height + 12)), display: false)
        }
    }

    /// 창에서 친 글로 타이머를 만든다. 끝난 타이머 위면 그것을 바꾸고, 아니면 이 창에 새로 쌓는다.
    @discardableResult
    func submit(_ text: String, in group: FloatingGroup) -> Bool {
        activeGroupID = group.id
        let current = group.currentID
        let replace = current.flatMap { controller.session($0) }.map { $0.isFinished } ?? false
        let isAdjust = text.trimmingCharacters(in: .whitespaces).first.map { $0 == "+" || $0 == "-" } ?? false
        let target = (replace || isAdjust) ? current : nil
        guard let id = controller.submit(text, target: target) else { return false }
        if target == nil { pendingPlacement[id] = group.id }
        return true
    }

    /// 이 타이머를 이 창에 넣는다(창의 메뉴에서 만든 타이머).
    func place(_ id: UUID, in group: FloatingGroup) {
        pendingPlacement[id] = group.id
        activeGroupID = group.id
    }

    func touched(_ group: FloatingGroup) {
        activeGroupID = group.id
    }

    func page(_ group: FloatingGroup, by step: Int) {
        guard group.timerIDs.count > 1 else { return }
        let index = group.currentID.flatMap { group.timerIDs.firstIndex(of: $0) } ?? 0
        let next = (index + step + group.timerIDs.count) % group.timerIDs.count
        group.currentID = group.timerIDs[next]
        save()
    }

    func select(_ id: UUID, in group: FloatingGroup) {
        group.currentID = id
        save()
    }

    /// 지금 보이는 타이머를 새 창으로 떼어 낸다.
    func detachCurrent(_ group: FloatingGroup) {
        guard group.timerIDs.count > 1, let id = group.currentID else { return }
        group.timerIDs.removeAll { $0 == id }
        group.currentID = group.timerIDs.last
        let new = FloatingGroup(timerIDs: [id], currentID: id)
        groups.append(new)
        cascade(new, from: group)
        save()
        reconcile()
    }

    /// ⌥ 누른 채 끌기: 지금 보이는 타이머를 같은 자리의 새 창으로 떼어 내고, 그 창을 바로 끌게 한다.
    /// 조금만 끌다 놓으면(원래 창 위) 다시 합쳐진다.
    func tearOff(_ group: FloatingGroup, event: NSEvent) -> Bool {
        guard let id = group.currentID, let source = group.panel,
              let panel = tearOff(group, id: id, frame: source.frame) else { return false }
        movedPanel = panel
        panel.performDrag(with: event)
        return true
    }

    /// 타이머 하나를 떼어 frame 자리의 새 창으로 만든다. 떨어질 때 한 번 톡 튄다.
    @discardableResult
    func tearOff(_ group: FloatingGroup, id: UUID, frame: NSRect) -> FloatingPanel? {
        guard group.timerIDs.count > 1, group.timerIDs.contains(id) else { return nil }
        group.timerIDs.removeAll { $0 == id }
        if group.currentID == id { group.currentID = group.timerIDs.last }
        let new = FloatingGroup(timerIDs: [id], currentID: id)
        groups.append(new)
        let panel = makePanel(new)
        panel.setFrame(frame, display: false)
        activeGroupID = new.id
        save()
        reconcile()
        panel.orderFrontRegardless()
        new.ui.mergePulse += 1
        return panel
    }

    /// 이만큼 끌면 든 카드가 떨어져 나간다(포인트).
    private static let tearDistance: CGFloat = 70
    private var tornOffGroups: Set<UUID> = []

    /// 길게 눌러 든 카드: 고무줄처럼 따라오다 멀어지면 새 창이 되어 마우스를 따라온다.
    private func lift(_ group: FloatingGroup, phase: FloatingPanel.LiftPhase) {
        switch phase {
        case .began:
            tornOffGroups.remove(group.id)
            group.ui.lifted = true
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        case .moved(let t):
            guard !tornOffGroups.contains(group.id) else { return }
            let distance = hypot(t.width, t.height)
            if distance > Self.tearDistance, let id = group.currentID, let frame = group.panel?.frame {
                tornOffGroups.insert(group.id)
                group.ui.lifted = false
                group.ui.liftOffset = .zero
                let newFrame = frame.offsetBy(dx: t.width, dy: -t.height)
                if let panel = tearOff(group, id: id, frame: newFrame) {
                    let mouse = NSEvent.mouseLocation
                    follow(panel, offset: NSPoint(x: mouse.x - newFrame.minX, y: mouse.y - newFrame.minY))
                }
            } else {
                let pull = 0.5 - distance / Self.tearDistance * 0.2
                group.ui.liftOffset = CGSize(width: t.width * pull, height: t.height * pull)
            }
        case .ended:
            group.ui.lifted = false
            group.ui.liftOffset = .zero
            tornOffGroups.remove(group.id)
        }
    }

    private var followTimer: Timer?

    /// 떼어 낸 창이 마우스를 따라온다(버튼을 놓을 때까지). 놓은 자리가 다른 창 위면 합친다.
    /// - offset: 창 왼쪽 아래 모서리에서 마우스까지의 거리
    func follow(_ panel: FloatingPanel, offset: NSPoint) {
        followTimer?.invalidate()
        movedPanel = panel
        updateDropPreview()
        followTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self, weak panel] timer in
            MainActor.assumeIsolated {
                guard let panel, NSEvent.pressedMouseButtons & 1 == 1 else {
                    self?.followTimer?.invalidate()
                    self?.followTimer = nil
                    return
                }
                let mouse = NSEvent.mouseLocation
                panel.setFrameOrigin(NSPoint(x: mouse.x - offset.x, y: mouse.y - offset.y))
            }
        }
    }

    /// 화면에서 이 창의 자리
    func frame(of group: FloatingGroup) -> NSRect? { group.panel?.frame }

    /// 조작 캡슐의 ⋯: 우클릭과 같은 메뉴를 마우스 위치에 띄운다.
    func showMenu(_ group: FloatingGroup) {
        guard let panel = group.panel, let view = panel.contentView else { return }
        let menu = TimerMenu.build(.floating(group), controller: controller, settings: settings, windows: self)
        let point = view.convert(panel.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        menu.popUp(positioning: nil, at: point, in: view)
    }

    /// 모든 창을 이 창 하나로 합친다.
    func mergeAll(into group: FloatingGroup) {
        for other in groups where other !== group {
            group.timerIDs.append(contentsOf: other.timerIDs)
            other.timerIDs = []
        }
        save()
        reconcile()
    }

    /// 타이머마다 창 하나씩.
    func separateAll() {
        for group in groups where group.timerIDs.count > 1 {
            let rest = group.timerIDs.filter { $0 != group.currentID }
            group.timerIDs = group.currentID.map { [$0] } ?? []
            var previous = group
            for id in rest {
                let new = FloatingGroup(timerIDs: [id], currentID: id)
                groups.append(new)
                cascade(new, from: previous)
                previous = new
            }
        }
        save()
        reconcile()
    }

    /// 창을 끌어 다른 창 위에 놓으면 합친다.
    /// 끌고 있는 창의 가운데가 올라가 있는 다른 창.
    private func dropTarget(for moved: FloatingPanel, source: FloatingGroup) -> FloatingGroup? {
        let center = NSPoint(x: moved.frame.midX, y: moved.frame.midY)
        return groups.first { $0 !== source && $0.panel?.isVisible == true && $0.panel!.frame.contains(center) }
    }

    /// 끄는 동안: 끄는 창은 흐리게, 놓으면 합쳐질 창은 테두리와 빈 점으로 미리 보여 준다.
    private func updateDropPreview() {
        guard let moved = movedPanel, let source = groups.first(where: { $0.panel === moved }) else { return }
        if !source.ui.isDragging { source.ui.isDragging = true }
        let target = dropTarget(for: moved, source: source)
        for group in groups where group !== source {
            let preview = group === target ? source.timerIDs.count : 0
            if group.ui.dropPreview != preview { group.ui.dropPreview = preview }
        }
    }

    private func dragEnded() {
        guard let moved = movedPanel else { return }
        movedPanel = nil
        for group in groups {
            group.ui.isDragging = false
            group.ui.dropPreview = 0
        }
        guard let source = groups.first(where: { $0.panel === moved }),
              let target = dropTarget(for: moved, source: source), let targetPanel = target.panel else { return }
        // 끌던 창이 대상 창 안으로 줄어들며 사라진 뒤 합친다.
        let into = targetPanel.frame.insetBy(dx: targetPanel.frame.width * 0.3, dy: targetPanel.frame.height * 0.3)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            moved.animator().setFrame(into, display: true)
            moved.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                target.timerIDs.append(contentsOf: source.timerIDs)
                target.currentID = source.currentID ?? target.currentID
                source.timerIDs = []
                self.activeGroupID = target.id
                target.ui.mergePulse += 1
                self.save()
                self.reconcile()
            }
        })
    }

    // MARK: - Panels

    func toggleFloating() {
        settings.showFloatingWindow.toggle()
    }

    private func makePanel(_ group: FloatingGroup) -> FloatingPanel {
        let panel = FloatingPanel()
        let root = FloatingTimerView(controller: controller, settings: settings, windows: self, group: group)
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.onHide = { [weak self] in self?.settings.showFloatingWindow = false }
        panel.onScale = { [weak self, weak group] in if let group { self?.scale(group, by: $0) } }
        panel.onOpacityScroll = { [weak self] in self?.stepOpacity(by: $0) }
        panel.onPage = { [weak self, weak group] in if let group { self?.page(group, by: $0) } }
        panel.onMoved = { [weak self, weak panel] in
            self?.movedPanel = panel
            self?.updateDropPreview()
        }
        panel.onNewTimer = { [weak group] in group?.ui.inputRequests += 1 }
        panel.canLift = { [weak group] in (group?.timerIDs.count ?? 0) > 1 }
        panel.onLift = { [weak self, weak group] phase in
            guard let self, let group else { return }
            self.lift(group, phase: phase)
        }
        panel.onTearOff = { [weak self, weak group] event in
            guard let self, let group else { return false }
            return self.tearOff(group, event: event)
        }
        panel.menuProvider = { [weak self, weak group] in
            guard let self, let group else { return NSMenu() }
            return TimerMenu.build(.floating(group), controller: controller, settings: settings, windows: self)
        }
        // 위치·크기는 macOS가 저장한다. 움직일 때마다 직접 디스크에 쓰지 않는다. (이전 앱의 B11)
        if AppDefaults.isSnapshotMode || !panel.setFrameUsingName(group.frameName) {
            panel.center()
            fit(group, panel: panel, styleChanged: true)
        }
        if !AppDefaults.isSnapshotMode { panel.setFrameAutosaveName(group.frameName) }
        group.panel = panel
        updateMinSize(group)
        return panel
    }

    // MARK: - Size

    private func currentText(_ group: FloatingGroup) -> String {
        let item = controller.item(group.currentID)
        let p = TimerPresentation(item: item, controller: controller, settings: settings)
        return p.text
    }

    /// 모양·형식·글꼴이 바뀌면 모든 창을 맞춘다.
    private var lastStyle: VisualStyle?

    private func styleChanged() {
        _ = (settings.visualStyle, settings.showDigitsWithVisual, settings.timeFormat, settings.textScale,
             settings.digitFont, settings.digitWeight)
        // 슬라이더로 글자 크기를 끄는 동안에는 애니메이션 없이 바로 맞춘다(끊기지 않게).
        let animate = lastStyle != settings.visualStyle
        lastStyle = settings.visualStyle
        for group in groups {
            guard let panel = group.panel else { continue }
            fit(group, panel: panel, styleChanged: true, animate: animate)
        }
    }

    /// 숫자가 길어져서(예: 59:59 → 1:00:00) 안 들어가면 넓힌다. 줄이지는 않는다.
    private func growIfNeeded() {
        _ = controller.now
        for group in groups {
            guard let panel = group.panel, panel.isVisible else { continue }
            let need = VisualLayout.minWidth(settings.visualStyle, height: panel.frame.height,
                                             text: currentText(group), settings: settings)
            if need > panel.frame.width + 0.5 { fit(group, panel: panel, styleChanged: false) }
        }
    }

    /// 지금 크기에서 가장 적게 바꿔 내용이 다 들어가게 한다.
    /// - 정사각형 모양(링·파이·링 안 숫자): 높이에 맞춰 정사각형
    /// - 나머지: 폭이 모자랄 때만 넓힌다
    private func fit(_ group: FloatingGroup, panel: FloatingPanel, styleChanged: Bool, animate: Bool = true) {
        let style = settings.visualStyle
        let small = settings.showDigitsWithVisual && style.canShowSmallDigits
        let old = panel.frame
        let h = max(VisualLayout.minHeight(style), old.height)
        let text = currentText(group)
        var w: CGFloat
        if let aspect = VisualLayout.aspect(style, smallDigits: small) {
            w = h * aspect
        } else {
            let need = VisualLayout.minWidth(style, height: h, text: text, settings: settings)
            w = max(need, styleChanged && old.width > need * 2.2 ? need * 1.3 : old.width)
        }
        w = min(w, panel.maxSize.width)
        updateMinSize(group)
        guard abs(w - old.width) > 0.5 || abs(h - old.height) > 0.5 else { return }
        let frame = NSRect(x: old.midX - w / 2, y: old.maxY - h, width: w, height: h)
        panel.setFrame(frame, display: true, animate: animate && styleChanged && panel.isVisible)
        panel.ensureOnScreen()
    }

    private func updateMinSize(_ group: FloatingGroup) {
        guard let panel = group.panel else { return }
        let style = settings.visualStyle
        let h = VisualLayout.minHeight(style)
        panel.minSize = NSSize(width: VisualLayout.minWidth(style, height: h, text: currentText(group), settings: settings),
                               height: h)
    }

    private var resizeStart: (frame: NSRect, mouse: NSPoint)?

    /// 가장자리를 끄는 동안 마우스 위치(화면 좌표)로 창 크기를 바꾼다. 창이 움직여도 흔들리지 않게 시작 시점 기준으로 계산한다.
    /// 최소 크기 아래로는 줄지 않고, 정사각형 모양은 비율을 지킨다.
    func resize(_ group: FloatingGroup, from position: FrameResizePosition?) {
        guard let panel = group.panel else { return }
        guard let position else {
            resizeStart = nil
            return
        }
        activeGroupID = group.id
        let mouse = NSEvent.mouseLocation
        if resizeStart == nil { resizeStart = (panel.frame, mouse) }
        guard let start = resizeStart else { return }
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        let horizontal: CGFloat = switch position {
        case .leading, .topLeading, .bottomLeading: -1
        case .trailing, .topTrailing, .bottomTrailing: 1
        default: 0
        }
        let vertical: CGFloat = switch position {
        case .top, .topLeading, .topTrailing: 1
        case .bottom, .bottomLeading, .bottomTrailing: -1
        default: 0
        }
        let style = settings.visualStyle
        let small = settings.showDigitsWithVisual && style.canShowSmallDigits
        var h = max(VisualLayout.minHeight(style), start.frame.height + vertical * dy)
        var w = start.frame.width + horizontal * dx
        if let aspect = VisualLayout.aspect(style, smallDigits: small) {
            // 더 많이 끈 쪽을 따른다
            let byWidth = (start.frame.width + horizontal * dx) / aspect
            let byHeight = start.frame.height + vertical * dy
            h = max(VisualLayout.minHeight(style), horizontal == 0 ? byHeight : vertical == 0 ? byWidth : max(byWidth, byHeight))
            w = h * aspect
        } else {
            w = max(w, VisualLayout.minWidth(style, height: h, text: currentText(group), settings: settings))
        }
        w = min(w, panel.maxSize.width)
        h = min(h, panel.maxSize.height)
        var f = start.frame
        f.size = NSSize(width: w, height: h)
        f.origin.x = horizontal < 0 ? start.frame.maxX - w : start.frame.minX
        // 위 가장자리를 끌면 아래를, 나머지는 위를 고정한다.
        f.origin.y = vertical > 0 ? start.frame.minY : start.frame.maxY - h
        panel.setFrame(f, display: true)
    }

    /// ⌘+ / ⌘- : 가운데를 기준으로 크기를 키우거나 줄인다.
    func scale(_ group: FloatingGroup, by factor: CGFloat) {
        guard let panel = group.panel else { return }
        let old = panel.frame
        let style = settings.visualStyle
        let h = min(max(old.height * factor, VisualLayout.minHeight(style)), panel.maxSize.height)
        let w = max(old.width * (h / old.height),
                    VisualLayout.minWidth(style, height: h, text: currentText(group), settings: settings))
        panel.setFrame(NSRect(x: old.midX - w / 2, y: old.midY - h / 2, width: min(w, panel.maxSize.width), height: h),
                       display: true, animate: true)
        panel.ensureOnScreen()
    }

    func stepOpacity(by delta: Double) {
        settings.backgroundStrength = ((settings.backgroundStrength + delta) * 20).rounded() / 20   // 5% 단위
    }

    /// 크기 메뉴: 높이를 정하고 폭은 모양 규칙대로.
    func resize(_ group: FloatingGroup, height: CGFloat) {
        guard let panel = group.panel else { return }
        let old = panel.frame
        let style = settings.visualStyle
        let small = settings.showDigitsWithVisual && style.canShowSmallDigits
        let h = max(height, VisualLayout.minHeight(style))
        let need = VisualLayout.minWidth(style, height: h, text: currentText(group), settings: settings)
        let w = VisualLayout.aspect(style, smallDigits: small).map { h * $0 } ?? max(need, (h * 2.4).rounded())
        panel.setFrame(NSRect(x: old.midX - w / 2, y: old.midY - h / 2, width: w, height: h), display: true, animate: true)
        panel.ensureOnScreen()
    }

    // MARK: - Other windows

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 680),
                                  styleMask: [.titled, .closable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = String(localized: "The Timer Settings")
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(
                rootView: SettingsView(settings: settings, controller: controller, windows: self))
            window.center()
            if !AppDefaults.isSnapshotMode { window.setFrameAutosaveName("TheTimerSettings") }
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func showStats() {
        if statsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
                                  styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = String(localized: "History")
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: StatsView(history: controller.history))
            window.center()
            if !AppDefaults.isSnapshotMode { window.setFrameAutosaveName("TheTimerStats") }
            statsWindow = window
        }
        NSApp.activate()
        statsWindow?.makeKeyAndOrderFront(nil)
    }

    /// 발표 모드: 화면 하나를 타이머로 가득 채운다. Esc로 닫는다.
    func present(_ timerID: UUID?) {
        let screen = group(containing: timerID ?? UUID())?.panel?.screen ?? NSScreen.main
        presentation?.close()
        let window = PresentationWindow(controller: controller, settings: settings, timerID: timerID ?? controller.primaryID,
                                        screen: screen ?? NSScreen.screens[0])
        window.onClose = { [weak self] in self?.presentation = nil }
        presentation = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

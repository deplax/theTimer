import AppKit
import Observation
import TimerCore

/// 앱의 모든 타이머. 메뉴바·팝오버·플로팅 창·단축어·URL이 모두 여기를 거친다.
@Observable
final class TimerController {
    static let shared = TimerController()
    static let maxTimers = 10

    /// 시작한 순서. 정지하면 빠진다.
    private(set) var items: [TimerItem]
    /// 화면이 그려야 할 현재 시각. 숫자가 바뀌는 순간에만 갱신된다.
    private(set) var now: Date = .now
    /// 끝났는데 사용자가 아직 확인하지 않은 타이머. 이동안 깜빡이고, 설정에 따라 소리가 반복된다.
    private(set) var alarming: Set<UUID> = []
    private(set) var recents: RecentsList
    /// 메뉴바에 늘 보일 타이머. nil이면 가장 먼저 끝나는 것.
    var pinnedID: UUID? { didSet { defaults.set(pinnedID?.uuidString, forKey: Self.pinnedKey) } }
    /// 캘린더 등에서 타이머를 만들지 못했을 때 잠깐 보일 말.
    private(set) var lastError: String?

    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let notifications: NotificationScheduler
    @ObservationIgnored let alerts: AlertCenter
    @ObservationIgnored let history: HistoryStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var tickTimer: Timer?
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var lastRemaining: [UUID: TimeInterval] = [:]
    /// 화면 잠금으로 멈춘 타이머. 풀면 이것만 다시 돈다.
    @ObservationIgnored private var pausedByLock: Set<UUID> = []

    private static let itemsKey = "timers.v3"
    private static let recentsKey = "recents.v2"
    private static let pinnedKey = "pinnedTimer"
    /// 앱이 꺼져 있던 동안 끝난 타이머는, 끝난 지 이만큼 넘게 지났으면 다시 울리지 않는다(OS 알림은 이미 왔다).
    private static let lateAlarmWindow: TimeInterval = 60

    init(settings: AppSettings = .shared, defaults: UserDefaults = AppDefaults.store) {
        self.settings = settings
        self.defaults = defaults
        self.notifications = NotificationScheduler()
        self.alerts = AlertCenter(settings: settings)
        self.history = HistoryStore()
        items = defaults.data(forKey: Self.itemsKey)
            .flatMap { try? JSONDecoder().decode([TimerItem].self, from: $0) } ?? []
        recents = defaults.data(forKey: Self.recentsKey)
            .flatMap { try? JSONDecoder().decode(RecentsList.self, from: $0) } ?? RecentsList()
        pinnedID = defaults.string(forKey: Self.pinnedKey).flatMap(UUID.init(uuidString:))

        notifications.onAction = { [weak self] action, id in self?.handle(action, id: id) }
        alerts.onAcknowledge = { [weak self] id in self?.acknowledge(id) }
        alerts.notificationPlays = { [weak notifications] sound in notifications?.notificationPlays(sound) ?? false }
        alerts.onSnooze = { [weak self] id, seconds in self?.snooze(id, by: seconds) }
        restoreAfterLaunch()
        observeSystem()
    }

    // MARK: - Reading

    func item(_ id: UUID?) -> TimerItem? {
        guard let id else { return nil }
        return items.first { $0.id == id }
    }

    func session(_ id: UUID?) -> TimerSession? { item(id)?.session }

    var isAlarming: Bool { !alarming.isEmpty }

    /// 메뉴바·단축어가 기본으로 다루는 타이머:
    /// 울리는 것 → 고정한 것 → 실행 중에 가장 먼저 끝나는 것 → 가장 최근 것.
    var primary: TimerItem? {
        if let ringing = items.last(where: { alarming.contains($0.id) }) { return ringing }
        if let pinned = item(pinnedID) { return pinned }
        let running = items.filter { $0.session?.isRunning == true && $0.session?.isStopwatch == false }
        if let soonest = running.min(by: { $0.session!.remaining(at: now) < $1.session!.remaining(at: now) }) {
            return soonest
        }
        return items.last
    }

    var primaryID: UUID? { primary?.id }

    // MARK: - Commands

    /// 입력창의 글을 적용한다. 해석할 수 없으면 nil.
    /// - target: 이 타이머를 바꾼다(플로팅 창의 입력). nil이면 새 타이머를 더한다(`+5`는 기본 타이머에).
    @discardableResult
    func submit(_ text: String, target: UUID? = nil, tint: String? = nil, sound: String? = nil) -> UUID? {
        let now = Date.now
        guard let parsed = InputParser.parse(text, now: now, defaultCycle: settings.repeatCycle) else { return nil }
        lastError = nil

        if case .adjust(let delta) = parsed.command {
            if let id = target ?? primaryID, item(id) != nil {
                adjust(id, by: delta)
                return id
            }
        }
        if case .nextEvent = parsed.command {
            let id = target ?? UUID()
            Task { await startUntilNextEvent(id: id, replacing: target != nil, name: parsed.name) }
            return id
        }

        var machine = TimerMachine()
        guard machine.apply(parsed, now: now) else { return nil }
        let id = place(machine, target: target, now: now, tint: tint, sound: sound)
        if let canonical = parsed.canonical, !canonical.isEmpty {
            recents.record(canonical)
            saveRecents()
        }
        return id
    }

    /// 새 타이머를 넣거나(target이 없으면) 그 타이머를 바꾼다.
    @discardableResult
    private func place(_ machine: TimerMachine, target: UUID?, now: Date, tint: String?, sound: String?,
                       id newID: UUID = UUID(), announce: Bool = true) -> UUID {
        let id: UUID
        if let target, let index = items.firstIndex(where: { $0.id == target }) {
            finishRecord(items[index], completed: false, at: now)
            clearAlarm(target)
            items[index] = TimerItem(id: target, machine: machine, startedAt: now, tint: tint, sound: sound)
            id = target
        } else {
            if items.count >= Self.maxTimers {
                // 꽉 찼으면 가장 오래된 끝난 타이머(없으면 가장 오래된 것)를 비운다.
                let victim = items.first { $0.session?.isFinished == true } ?? items[0]
                remove(victim.id, record: true)
            }
            items.append(TimerItem(id: newID, machine: machine, startedAt: now, tint: tint, sound: sound))
            id = newID
        }
        lastRemaining[id] = nil
        Task { await notifications.requestAuthorizationIfNeeded() }
        stateChanged(reschedule: true)
        if announce, let session = item(id)?.session {
            Shortcuts.run(settings.shortcutOnStart, input: session.name ?? session.canonical)
        }
        return id
    }

    private func startUntilNextEvent(id: UUID, replacing: Bool, name: String?) async {
        switch await CalendarLookup.nextEvent() {
        case .success(let event):
            let now = Date.now
            var machine = TimerMachine()
            let input = ParsedInput(command: .until(event.start), canonical: "next" + (name.map { " " + $0 } ?? ""),
                                    name: name ?? event.title)
            guard machine.apply(input, now: now) else {
                lastError = String(localized: "No upcoming events")
                return
            }
            place(machine, target: replacing ? id : nil, now: now, tint: nil, sound: nil, id: id)
            recents.record("next")
            saveRecents()
        case .failure(let error):
            lastError = error.message
        }
    }

    func togglePause(_ id: UUID? = nil) {
        guard let id = id ?? primaryID else { return }
        clearAlarm(id)
        mutate(id) { item, now in
            let wasPaused = item.session?.isPaused == true
            guard item.machine.togglePause(now: now) else { return false }
            if wasPaused, let p = item.pausedAt {
                item.pausedTotal += now.timeIntervalSince(p)
                item.pausedAt = nil
            } else if !wasPaused {
                item.pausedAt = now
            }
            return true
        }
    }

    func adjust(_ id: UUID? = nil, by delta: TimeInterval) {
        guard let id = id ?? primaryID else {
            if delta > 0 { submit("+\(Int(delta))s") }
            return
        }
        clearAlarm(id)
        mutate(id) { item, now in item.machine.adjust(by: delta, now: now) }
    }

    private func snooze(_ id: UUID?, by seconds: TimeInterval) {
        if let id, item(id) != nil {
            adjust(id, by: seconds)
        } else {
            submit("+\(Int(seconds))s")
        }
    }

    func lap(_ id: UUID? = nil) {
        guard let id = id ?? primaryID else { return }
        mutate(id) { item, now in item.machine.lap(now: now) }
    }

    func skipStep(_ id: UUID? = nil) {
        guard let id = id ?? primaryID, let index = items.firstIndex(where: { $0.id == id }) else { return }
        let events = items[index].machine.skipStep(now: .now)
        handle(events, for: items[index])
        stateChanged(reschedule: true)
    }

    /// 같은 설정으로 처음부터 다시
    func restart(_ id: UUID? = nil) {
        guard let id = id ?? primaryID, let item = item(id), let session = item.session else { return }
        submit(session.canonical.isEmpty ? InputParser.durationCanonical(session.total) : session.canonical,
               target: id, tint: item.tint, sound: item.sound)
    }

    /// 정지: 타이머를 지우지 않고 처음 상태(멈춤)로 되돌린다. 다시 누르면 처음부터 시작.
    func stop(_ id: UUID? = nil) {
        guard let id = id ?? primaryID, let item = item(id), let session = item.session else { return }
        let now = Date.now
        let canonical = session.canonical.isEmpty ? InputParser.durationCanonical(session.total) : session.canonical
        var machine = TimerMachine()
        guard let parsed = InputParser.parse(canonical, now: now, defaultCycle: settings.repeatCycle),
              machine.apply(parsed, now: now), machine.pause(now: now) else {
            delete(id)
            return
        }
        place(machine, target: id, now: now, tint: item.tint, sound: item.sound, announce: false)
        if let index = items.firstIndex(where: { $0.id == id }) { items[index].pausedAt = now }
    }

    /// 삭제: 타이머를 없앤다.
    func delete(_ id: UUID? = nil) {
        guard let id = id ?? primaryID else { return }
        remove(id, record: true)
        stateChanged(reschedule: true)
    }

    func deleteAll() {
        for item in items { remove(item.id, record: true) }
        stateChanged(reschedule: true)
    }

    /// 울리는 알람을 확인한다(nil이면 모두). 초과 시간 표시를 안 쓰면 끝난 타이머를 정리한다.
    func acknowledge(_ id: UUID? = nil) {
        let targets = id.map { [$0] } ?? Array(alarming)
        guard !targets.isEmpty else { return }
        for target in targets {
            clearAlarm(target)
            if !settings.showOvertime, session(target)?.isFinished == true {
                remove(target, record: false)
            }
        }
        stateChanged(reschedule: false)
    }

    func toggleFavorite(_ canonical: String) {
        recents.toggleFavorite(canonical)
        saveRecents()
    }

    func removeRecent(_ canonical: String) {
        recents.removeRecent(canonical)
        saveRecents()
    }

    /// 메뉴바에 늘 이 타이머를 보인다(다시 누르면 풀림).
    func togglePin(_ id: UUID) {
        pinnedID = pinnedID == id ? nil : id
    }

    private func mutate(_ id: UUID, _ change: (inout TimerItem, Date) -> Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        if change(&items[index], .now) { stateChanged(reschedule: true) }
    }

    private func remove(_ id: UUID, record: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        if record { finishRecord(items[index], completed: false, at: .now) }
        clearAlarm(id)
        notifications.removeDelivered(for: id)
        items.remove(at: index)
        lastRemaining[id] = nil
        pausedByLock.remove(id)
        if pinnedID == id { pinnedID = nil }
    }

    /// 기록: 끝까지 간 타이머(completed)와, 30초 넘게 쓰다 멈춘 타이머·스톱워치.
    private func finishRecord(_ item: TimerItem, completed: Bool, at date: Date) {
        guard settings.keepHistory, let session = item.session else { return }
        if session.isFinished && !completed { return }   // 끝날 때 이미 기록함
        let end: Date = if case .finished(let e) = session.status { e } else { date }
        let duration = item.activeDuration(until: end)
        guard completed || duration >= 30 else { return }
        history.add(HistoryEntry(name: session.name, canonical: session.canonical,
                                 kind: session.isStopwatch ? .stopwatch : session.plan != nil ? .plan : .timer,
                                 start: item.startedAt, end: end, duration: duration, completed: completed))
    }

    // MARK: - Ticking

    private func restoreAfterLaunch() {
        let now = Date.now
        for index in items.indices {
            let events = items[index].machine.tick(now: now)
            guard let s = items[index].session, events.contains(.finished) else { continue }
            finishRecord(items[index], completed: true, at: now)
            if s.overtime(at: now) <= Self.lateAlarmWindow {
                alarming.insert(items[index].id)
                alerts.finished(items[index], now: now)
            }
        }
        if !settings.showOvertime {
            // 꺼져 있는 동안 끝났고 초과 시간도 안 보는 설정이면 조용히 정리한다.
            items.removeAll { $0.session?.isFinished == true && !alarming.contains($0.id) }
        }
        items.removeAll { $0.session == nil }
        stateChanged(reschedule: true)
    }

    private func observeSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        // 잠자기에서 깨어나면 지난 시간을 반영하고 알림을 다시 맞춘다.
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(reschedule: true) }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(reschedule: true) }
        })
        let dnc = DistributedNotificationCenter.default()
        observers.append(dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenLocked(true) }
        })
        observers.append(dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenLocked(false) }
        })
    }

    private func screenLocked(_ locked: Bool) {
        guard settings.pauseWhenLocked else {
            pausedByLock.removeAll()
            return
        }
        if locked {
            for item in items where item.session?.isRunning == true {
                pausedByLock.insert(item.id)
                togglePause(item.id)
            }
        } else {
            for id in pausedByLock where session(id)?.isPaused == true { togglePause(id) }
            pausedByLock.removeAll()
        }
    }

    private func tick(reschedule: Bool = false) {
        let now = Date.now
        var anyEvent = false
        for index in items.indices {
            let events = items[index].machine.tick(now: now)
            if !events.isEmpty {
                anyEvent = true
                handle(events, for: items[index])
            }
            checkCountdownAlerts(items[index], now: now)
        }
        stateChanged(reschedule: reschedule, persist: anyEvent)
        if anyEvent {
            // 끝난(단계가 바뀐) 바로 그 순간에 예약을 지우고 다시 잡으면, OS가 아직 보내지 않은
            // 방금 그 알림까지 지워진다. 앞으로의 예약은 이미 다 잡혀 있으니 OS가 보낼 시간을 준 뒤에 정리한다.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(3))
                self?.rescheduleNotifications()
            }
        }
    }

    private func handle(_ events: [TimerEvent], for item: TimerItem) {
        for event in events {
            switch event {
            case .finished:
                finishRecord(item, completed: true, at: .now)
                alarming.insert(item.id)
                alerts.finished(item, now: .now)
                Shortcuts.run(settings.shortcutOnFinish, input: item.session?.name ?? item.session?.canonical ?? "")
            case .stepStarted:
                alerts.stepStarted(item)
            }
        }
    }

    /// 미리 알림("5분 남음")과 마지막 10초 비프. 남은 시간이 기준을 막 넘었을 때 한 번.
    private func checkCountdownAlerts(_ item: TimerItem, now: Date) {
        guard let session = item.session, case .running = session.status else {
            lastRemaining[item.id] = nil
            return
        }
        let remaining = session.remaining(at: now)
        defer { lastRemaining[item.id] = remaining }
        guard let previous = lastRemaining[item.id] else { return }
        // 계획의 중간 단계가 아니라 타이머 전체가 끝나는 경우만
        guard session.plan == nil || session.upcomingEndsTimer else { return }
        for minutes in settings.preAlertMinutes.sorted(by: >) {
            let mark = TimeInterval(minutes * 60)
            if previous > mark, remaining <= mark, remaining > 0, session.total > mark {
                alerts.preAlert(item, minutes: minutes)
            }
        }
        if settings.countdownBeeps, remaining > 0.5, remaining <= 10.5,
           TimeFormatter.shownSeconds(remaining: remaining) != TimeFormatter.shownSeconds(remaining: previous) {
            alerts.beep()
        }
    }

    /// - persist: 상태가 실제로 바뀌었을 때만 저장한다. 1초마다 숫자만 바뀔 때는 저장하지 않는다.
    private func stateChanged(reschedule: Bool, persist shouldPersist: Bool = true) {
        now = .now
        if shouldPersist {
            persist()
            WidgetBridge.publish(items: items, primary: primaryID)
        }
        if reschedule { rescheduleNotifications() }
        scheduleNextTick()
        updateActivity()
    }

    func rescheduleNotifications() {
        notifications.reschedule(items: items, settings: settings, now: .now)
    }

    /// 화면 숫자가 바뀌는 순간에 맞춰 다음 갱신을 잡는다. 1초 주기로 돌리면 숫자가 밀리거나 건너뛴다. (이전 앱의 B3)
    private func scheduleNextTick() {
        tickTimer?.invalidate()
        tickTimer = nil
        let now = Date.now
        guard let next = items.compactMap({ $0.machine.nextDisplayChange(after: now) }).min() else { return }
        let timer = Timer(fire: next.addingTimeInterval(0.005), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    /// 타이머가 도는 동안 App Nap에 걸려 메뉴바 숫자가 멈추지 않게 한다. 시스템 잠자기는 막지 않는다. (이전 앱의 B5)
    private func updateActivity() {
        let needed = items.contains { $0.session?.isRunning == true } || isAlarming
        if needed, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep],
                reason: "Timer is running")
        } else if !needed, let a = activity {
            ProcessInfo.processInfo.endActivity(a)
            activity = nil
        }
    }

    private func clearAlarm(_ id: UUID) {
        guard alarming.contains(id) else { return }
        alarming.remove(id)
        alerts.stopAlarm(id, othersRinging: !alarming.isEmpty)
    }

    private func handle(_ action: NotificationScheduler.Action, id: UUID?) {
        switch action {
        case .snooze(let seconds):
            snooze(id, by: seconds)
        case .dismiss, .open:
            if let id, alarming.contains(id) { acknowledge(id) } else if id == nil { acknowledge() }
        }
    }

    // MARK: - Persistence

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: Self.itemsKey)
        }
    }

    private func saveRecents() {
        if let data = try? JSONEncoder().encode(recents) {
            defaults.set(data, forKey: Self.recentsKey)
        }
    }
}

extension TimerSession {
    /// 지금 단계가 끝나면 타이머 전체가 끝나는지(계획의 마지막 단계).
    var upcomingEndsTimer: Bool {
        guard let plan, let rounds = plan.rounds else { return plan == nil }
        return stepIndex == plan.steps.count - 1 && round == rounds - 1
    }
}

/// 단축어 앱의 단축어를 이름으로 실행한다. (샌드박스 안이라 URL로 연다)
enum Shortcuts {
    static func run(_ name: String, input: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !AppDefaults.isSnapshotMode else { return }
        var comps = URLComponents()
        comps.scheme = "shortcuts"
        comps.host = "run-shortcut"
        comps.queryItems = [URLQueryItem(name: "name", value: name),
                            URLQueryItem(name: "input", value: "text"),
                            URLQueryItem(name: "text", value: input)]
        guard let url = comps.url else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.open(url, configuration: config)
    }
}

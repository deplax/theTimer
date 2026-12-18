import AppKit
import Observation
import TimerCore

/// 앱 전체가 공유하는 타이머 하나. 메뉴바·팝오버·플로팅 창·단축어·URL이 모두 여기를 거친다.
@Observable
final class TimerController {
    static let shared = TimerController()

    private(set) var machine: TimerMachine
    /// 화면이 그려야 할 현재 시각. 숫자가 바뀌는 순간에만 갱신된다.
    private(set) var now: Date = .now
    /// 끝났는데 사용자가 아직 확인하지 않음. 이동안 숫자가 깜빡이고, 설정에 따라 소리가 반복된다.
    private(set) var isAlarming = false
    private(set) var recents: RecentsList

    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let notifications: NotificationScheduler
    @ObservationIgnored let alarm = AlarmPlayer()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var tickTimer: Timer?
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private static let machineKey = "timerMachine.v2"
    private static let recentsKey = "recents.v2"
    /// 앱이 꺼져 있던 동안 끝난 타이머는, 끝난 지 이만큼 넘게 지났으면 다시 울리지 않는다(OS 알림은 이미 왔다).
    private static let lateAlarmWindow: TimeInterval = 60

    var session: TimerSession? { machine.session }

    init(settings: AppSettings = .shared, defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
        self.notifications = NotificationScheduler()
        // 이전 버전은 Map.toString()을 손으로 파싱했다. 이제 JSON(Codable)으로 저장한다.
        machine = defaults.data(forKey: Self.machineKey)
            .flatMap { try? JSONDecoder().decode(TimerMachine.self, from: $0) } ?? TimerMachine()
        recents = defaults.data(forKey: Self.recentsKey)
            .flatMap { try? JSONDecoder().decode(RecentsList.self, from: $0) } ?? RecentsList()

        notifications.onAction = { [weak self] action in self?.handle(action) }
        restoreAfterLaunch()
        observeSystem()
    }

    private func restoreAfterLaunch() {
        let now = Date.now
        let events = machine.tick(now: now)
        if events.contains(.finished), let s = machine.session, s.overtime(at: now) <= Self.lateAlarmWindow {
            startAlarm()
        } else if machine.session?.isFinished == true && !settings.showOvertime {
            // 꺼져 있는 동안 끝났고 초과 시간도 안 보는 설정이면 조용히 정리한다.
            machine.stop()
        }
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
    }

    // MARK: - Commands

    /// 입력창의 글을 적용한다. 해석할 수 없으면 false.
    @discardableResult
    func submit(_ text: String) -> Bool {
        let now = Date.now
        guard let parsed = InputParser.parse(text, now: now, defaultCycle: settings.repeatCycle) else { return false }
        stopAlarm()
        guard machine.apply(parsed, now: now) else { return false }
        if let canonical = parsed.canonical {
            recents.record(canonical)
            saveRecents()
        }
        Task { await notifications.requestAuthorizationIfNeeded() }
        stateChanged(reschedule: true)
        return true
    }

    func togglePause() {
        stopAlarm()
        if machine.togglePause(now: .now) { stateChanged(reschedule: true) }
    }

    func adjust(by delta: TimeInterval) {
        stopAlarm()
        if machine.adjust(by: delta, now: .now) { stateChanged(reschedule: true) }
    }

    func stop() {
        stopAlarm()
        machine.stop()
        stateChanged(reschedule: true)
    }

    /// 울리는 알람을 확인한다. 초과 시간 표시를 안 쓰면 끝난 타이머를 정리한다.
    func acknowledge() {
        guard isAlarming || session?.isFinished == true else { return }
        stopAlarm()
        if !settings.showOvertime, session?.isFinished == true {
            machine.stop()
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

    // MARK: - Ticking

    private func tick(reschedule: Bool = false) {
        let now = Date.now
        let events = machine.tick(now: now)
        for event in events {
            switch event {
            case .finished:
                startAlarm()
            case .phaseStarted:
                // 반복 모드의 구간 전환은 한 번만 울린다.
                alarm.play(settings.sound, loop: false)
            }
        }
        stateChanged(reschedule: reschedule || !events.isEmpty)
    }

    private func stateChanged(reschedule: Bool) {
        now = .now
        persist()
        if reschedule {
            notifications.reschedule(for: machine, sound: settings.sound != .none, now: now)
        }
        scheduleNextTick()
        updateActivity()
    }

    /// 화면 숫자가 바뀌는 순간에 맞춰 다음 갱신을 잡는다. 1초 주기로 돌리면 숫자가 밀리거나 건너뛴다. (이전 앱의 B3)
    private func scheduleNextTick() {
        tickTimer?.invalidate()
        tickTimer = nil
        guard let next = machine.nextDisplayChange(after: .now) else { return }
        let timer = Timer(fire: next.addingTimeInterval(0.005), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    /// 타이머가 도는 동안 App Nap에 걸려 메뉴바 숫자가 멈추지 않게 한다. 시스템 잠자기는 막지 않는다. (이전 앱의 B5)
    private func updateActivity() {
        let needed = session?.isRunning == true || isAlarming
        if needed, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep],
                reason: "Timer is running")
        } else if !needed, let a = activity {
            ProcessInfo.processInfo.endActivity(a)
            activity = nil
        }
    }

    // MARK: - Alarm

    private func startAlarm() {
        isAlarming = true
        alarm.play(settings.sound, loop: settings.repeatAlarm)
    }

    private func stopAlarm() {
        isAlarming = false
        alarm.stop()
    }

    private func handle(_ action: NotificationScheduler.Action) {
        switch action {
        case .snooze(let seconds):
            adjust(by: seconds)
        case .dismiss, .open:
            acknowledge()
        }
    }

    // MARK: - Persistence

    private func persist() {
        if let data = try? JSONEncoder().encode(machine) {
            defaults.set(data, forKey: Self.machineKey)
        }
    }

    private func saveRecents() {
        if let data = try? JSONEncoder().encode(recents) {
            defaults.set(data, forKey: Self.recentsKey)
        }
    }
}

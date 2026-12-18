import Foundation

/// 타이머 하나의 상태 전이. 시각은 모두 바깥에서 넣어 주므로 테스트에서 시간을 마음대로 움직일 수 있다.
public struct TimerMachine: Codable, Equatable, Sendable {
    public private(set) var session: TimerSession?

    /// 시간을 빼서 남은 시간이 이보다 작아지지는 않는다. (스크롤로 실수로 끝내 버리는 것을 막는다)
    public static let minimumRemainingAfterAdjust: TimeInterval = 1

    public init(session: TimerSession? = nil) {
        self.session = session
    }

    /// 입력을 적용한다. 적용할 수 없으면 false. (`nextEvent`는 앱이 시각으로 바꿔서 넣는다)
    @discardableResult
    public mutating func apply(_ input: ParsedInput, now: Date) -> Bool {
        let canonical = input.canonical ?? ""
        switch input.command {
        case .duration(let d):
            session = TimerSession(status: .running(end: now.addingTimeInterval(d)), total: d,
                                   canonical: canonical, name: input.name)
            return true
        case .until(let date):
            let d = date.timeIntervalSince(now)
            guard d >= 1 else { return false }
            session = TimerSession(status: .running(end: date), total: d, canonical: canonical, name: input.name)
            return true
        case .plan(let plan):
            guard let first = plan.steps.first, plan.rounds ?? 1 > 0 else { return false }
            session = TimerSession(status: .running(end: now.addingTimeInterval(first.length)), total: first.length,
                                   canonical: canonical, name: input.name, plan: plan)
            return true
        case .stopwatch:
            session = TimerSession(status: .counting(start: now), total: 0, canonical: canonical, name: input.name)
            return true
        case .adjust(let delta):
            return adjust(by: delta, now: now)
        case .nextEvent:
            return false
        }
    }

    /// 시간을 더하거나 뺀다.
    /// - 타이머가 없을 때 `+N`은 N짜리 타이머를 시작한다.
    /// - 끝난 타이머에 `+N`은 N 뒤에 다시 울리게 한다(다시 알림).
    @discardableResult
    public mutating func adjust(by delta: TimeInterval, now: Date) -> Bool {
        guard delta != 0 else { return false }
        guard var s = session else {
            guard delta > 0 else { return false }
            session = TimerSession(status: .running(end: now.addingTimeInterval(delta)), total: delta,
                                   canonical: InputParser.durationCanonical(delta))
            return true
        }
        switch s.status {
        case .running(let end):
            let minEnd = now.addingTimeInterval(Self.minimumRemainingAfterAdjust)
            let newEnd = max(minEnd, end.addingTimeInterval(delta))
            s.total = max(s.total + newEnd.timeIntervalSince(end), newEnd.timeIntervalSince(now))
            s.status = .running(end: newEnd)
        case .paused(let remaining):
            let newRemaining = max(Self.minimumRemainingAfterAdjust, remaining + delta)
            s.total = max(s.total + (newRemaining - remaining), newRemaining)
            s.status = .paused(remaining: newRemaining)
        case .finished:
            guard delta > 0 else { return false }
            s.status = .running(end: now.addingTimeInterval(delta))
            s.total = delta
            s.plan = nil
            s.stepIndex = 0
        case .counting, .countPaused:
            return false
        }
        session = s
        return true
    }

    /// 실행 중일 때만 멈춘다. 끝난 타이머는 멈출 수 없다. (이전 앱의 B2)
    @discardableResult
    public mutating func pause(now: Date) -> Bool {
        guard var s = session else { return false }
        switch s.status {
        case .running(let end):
            let remaining = end.timeIntervalSince(now)
            guard remaining > 0 else { return false }
            s.status = .paused(remaining: remaining)
        case .counting(let start):
            s.status = .countPaused(elapsed: max(0, now.timeIntervalSince(start)))
        default:
            return false
        }
        session = s
        return true
    }

    @discardableResult
    public mutating func resume(now: Date) -> Bool {
        guard var s = session else { return false }
        switch s.status {
        case .paused(let remaining): s.status = .running(end: now.addingTimeInterval(remaining))
        case .countPaused(let elapsed): s.status = .counting(start: now.addingTimeInterval(-elapsed))
        default: return false
        }
        session = s
        return true
    }

    @discardableResult
    public mutating func togglePause(now: Date) -> Bool {
        guard let s = session else { return false }
        return s.isPaused ? resume(now: now) : pause(now: now)
    }

    /// 스톱워치 랩. 경과 시간을 기록한다.
    @discardableResult
    public mutating func lap(now: Date) -> Bool {
        guard var s = session, s.isStopwatch else { return false }
        s.laps.append(s.elapsed(at: now))
        session = s
        return true
    }

    /// 반복·루틴에서 지금 단계를 건너뛴다.
    @discardableResult
    public mutating func skipStep(now: Date) -> [TimerEvent] {
        guard var s = session, s.plan != nil else { return [] }
        switch s.status {
        case .running, .paused:
            s.status = .running(end: now)
            session = s
            return tick(now: now)
        default:
            return []
        }
    }

    public mutating func stop() {
        session = nil
    }

    /// 시간이 흐른 것을 반영한다. 일어난 일을 돌려준다.
    /// 단계는 앞 단계의 끝을 기준으로 이어 붙여서 오차가 쌓이지 않는다.
    /// 앱이 꺼져 있던 동안 여러 단계가 지나갔다면 한꺼번에 건너뛰고 마지막 일만 알린다.
    public mutating func tick(now: Date) -> [TimerEvent] {
        guard var s = session, case .running(var end) = s.status, end <= now else { return [] }
        guard let plan = s.plan, !plan.steps.isEmpty else {
            s.status = .finished(end: end)
            session = s
            return [.finished]
        }
        var last: TimerEvent?
        var guardCount = 0
        while end <= now && guardCount < 100_000 {
            guardCount += 1
            if !(s.currentStep?.isRest ?? false) { s.completedFocusCount += 1 }
            s.stepIndex += 1
            if s.stepIndex >= plan.steps.count {
                s.stepIndex = 0
                s.round += 1
                if let rounds = plan.rounds, s.round >= rounds {
                    s.stepIndex = plan.steps.count - 1
                    s.status = .finished(end: end)
                    session = s
                    return [.finished]
                }
            }
            let step = plan.steps[s.stepIndex]
            end = end.addingTimeInterval(step.length)
            s.total = step.length
            last = .stepStarted(index: s.stepIndex, isRest: step.isRest)
        }
        s.status = .running(end: end)
        session = s
        return last.map { [$0] } ?? []
    }

    /// 알림을 예약할 앞으로의 경계들. 계획이 있으면 `limit`개까지 이어서 계산한다.
    public func upcomingBoundaries(limit: Int = 8) -> [TimerBoundary] {
        guard let s = session, case .running(let end) = s.status else { return [] }
        guard let plan = s.plan, !plan.steps.isEmpty else {
            return [TimerBoundary(date: end, nextStep: nil)]
        }
        var result: [TimerBoundary] = []
        var date = end
        var index = s.stepIndex
        var round = s.round
        while result.count < max(1, limit) {
            index += 1
            if index >= plan.steps.count {
                index = 0
                round += 1
                if let rounds = plan.rounds, round >= rounds {
                    result.append(TimerBoundary(date: date, nextStep: nil))
                    break
                }
            }
            let step = plan.steps[index]
            result.append(TimerBoundary(date: date, nextStep: step))
            date = date.addingTimeInterval(step.length)
        }
        return result
    }

    /// 화면의 숫자가 다음에 바뀌는 시각. 이때 맞춰 갱신하면 숫자가 밀리거나 건너뛰지 않는다. (이전 앱의 B3)
    /// - granularity: 화면에 보이는 가장 작은 단위(초). 분만 보이면 60.
    public func nextDisplayChange(after now: Date, granularity: TimeInterval = 1) -> Date? {
        guard let s = session else { return nil }
        let g = max(0.001, granularity)
        switch s.status {
        case .paused, .countPaused:
            return nil
        case .running(let end):
            let remaining = end.timeIntervalSince(now)
            if remaining <= 0 { return now }
            // 표시는 올림이므로, 남은 시간이 지금 보이는 값 아래로 내려가는 순간에 바뀐다.
            let shown = ((remaining - TimeFormatter.epsilon) / g).rounded(.up) * g
            return end.addingTimeInterval(-(shown - g))
        case .finished(let end):
            let elapsed = max(0, now.timeIntervalSince(end))
            return end.addingTimeInterval(((elapsed + TimeFormatter.epsilon) / g).rounded(.down) * g + g)
        case .counting(let start):
            let elapsed = max(0, now.timeIntervalSince(start))
            return start.addingTimeInterval(((elapsed + TimeFormatter.epsilon) / g).rounded(.down) * g + g)
        }
    }
}

/// 여러 타이머 중 하나. 상태(machine)와 기록·꾸밈에 필요한 값.
public struct TimerItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var machine: TimerMachine
    /// 이번 타이머를 시작한 시각(바꿔서 다시 시작하면 새로).
    public var startedAt: Date
    /// 일시정지를 시작한 시각과 지금까지 멈춰 있던 시간. 실제로 흐른 시간을 기록할 때 쓴다.
    public var pausedAt: Date?
    public var pausedTotal: TimeInterval
    /// 이 타이머만의 강조색·알림음(프리셋에서 온다). nil이면 설정값.
    public var tint: String?
    public var sound: String?

    public init(id: UUID = UUID(), machine: TimerMachine, startedAt: Date, tint: String? = nil, sound: String? = nil) {
        self.id = id
        self.machine = machine
        self.startedAt = startedAt
        self.pausedAt = nil
        self.pausedTotal = 0
        self.tint = tint
        self.sound = sound
    }

    public var session: TimerSession? { machine.session }

    /// 멈춰 있던 시간을 뺀, 실제로 흐른 시간.
    public func activeDuration(until end: Date) -> TimeInterval {
        let paused = pausedTotal + (pausedAt.map { max(0, end.timeIntervalSince($0)) } ?? 0)
        return max(0, end.timeIntervalSince(startedAt) - paused)
    }
}

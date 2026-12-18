import Foundation

/// 타이머 상태 전이. 시각은 모두 바깥에서 넣어 주므로 테스트에서 시간을 마음대로 움직일 수 있다.
public struct TimerMachine: Codable, Equatable, Sendable {
    public private(set) var session: TimerSession?

    /// 시간을 빼서 남은 시간이 이보다 작아지지는 않는다. (스크롤로 실수로 끝내 버리는 것을 막는다)
    public static let minimumRemainingAfterAdjust: TimeInterval = 1

    public init(session: TimerSession? = nil) {
        self.session = session
    }

    /// 입력을 적용한다. 적용할 수 없으면 false.
    @discardableResult
    public mutating func apply(_ input: ParsedInput, now: Date) -> Bool {
        switch input.command {
        case .duration(let d):
            startRun(length: d, canonical: input.canonical ?? InputParser.durationCanonical(d), now: now)
            return true
        case .until(let date):
            let d = date.timeIntervalSince(now)
            guard d >= 1 else { return false }
            session = TimerSession(status: .running(end: date), total: d,
                                   canonical: input.canonical ?? InputParser.durationCanonical(d))
            return true
        case .cycle(let focus, let rest):
            session = TimerSession(status: .running(end: now.addingTimeInterval(focus)), total: focus,
                                   canonical: input.canonical ?? "", cycle: RepeatCycle(focus: focus, rest: rest),
                                   phase: .focus)
            return true
        case .adjust(let delta):
            return adjust(by: delta, now: now)
        }
    }

    private mutating func startRun(length: TimeInterval, canonical: String, now: Date) {
        session = TimerSession(status: .running(end: now.addingTimeInterval(length)), total: length,
                               canonical: canonical)
    }

    /// 시간을 더하거나 뺀다.
    /// - 타이머가 없을 때 `+N`은 N짜리 타이머를 시작한다.
    /// - 끝난 타이머에 `+N`은 N 뒤에 다시 울리게 한다(다시 알림).
    @discardableResult
    public mutating func adjust(by delta: TimeInterval, now: Date) -> Bool {
        guard delta != 0 else { return false }
        guard var s = session else {
            guard delta > 0 else { return false }
            startRun(length: delta, canonical: InputParser.durationCanonical(delta), now: now)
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
            s.cycle = nil
            s.phase = .focus
        }
        session = s
        return true
    }

    /// 실행 중일 때만 멈춘다. 끝난 타이머는 멈출 수 없다. (이전 앱의 B2)
    @discardableResult
    public mutating func pause(now: Date) -> Bool {
        guard var s = session, case .running(let end) = s.status else { return false }
        let remaining = end.timeIntervalSince(now)
        guard remaining > 0 else { return false }
        s.status = .paused(remaining: remaining)
        session = s
        return true
    }

    @discardableResult
    public mutating func resume(now: Date) -> Bool {
        guard var s = session, case .paused(let remaining) = s.status else { return false }
        s.status = .running(end: now.addingTimeInterval(remaining))
        session = s
        return true
    }

    @discardableResult
    public mutating func togglePause(now: Date) -> Bool {
        guard let s = session else { return false }
        return s.isPaused ? resume(now: now) : pause(now: now)
    }

    public mutating func stop() {
        session = nil
    }

    /// 시간이 흐른 것을 반영한다. 일어난 일을 돌려준다.
    /// 반복 모드는 구간 끝을 기준으로 다음 구간을 이어 붙여서 오차가 쌓이지 않는다.
    /// 앱이 꺼져 있던 동안 여러 구간이 지나갔다면 한꺼번에 건너뛴다.
    public mutating func tick(now: Date) -> [TimerEvent] {
        guard var s = session, case .running(var end) = s.status, end <= now else { return [] }
        guard let cycle = s.cycle else {
            s.status = .finished(end: end)
            session = s
            return [.finished]
        }
        var events: [TimerEvent] = []
        var guardCount = 0
        while end <= now && guardCount < 10_000 {
            if s.phase == .focus { s.completedFocusCount += 1 }
            s.phase = s.phase == .focus ? .rest : .focus
            let length = s.phase == .focus ? cycle.focus : cycle.rest
            end = end.addingTimeInterval(length)
            s.total = length
            events.append(.phaseStarted(s.phase))
            guardCount += 1
        }
        s.status = .running(end: end)
        session = s
        // 오래 꺼져 있다가 켜졌으면 마지막 전환만 알린다.
        return events.last.map { [$0] } ?? []
    }

    /// 알림을 예약할 앞으로의 경계들. 반복 모드면 `limit`개까지 이어서 계산한다.
    public func upcomingBoundaries(limit: Int = 8) -> [TimerBoundary] {
        guard let s = session, case .running(let end) = s.status else { return [] }
        guard let cycle = s.cycle else {
            return [TimerBoundary(date: end, nextPhase: nil, nextLength: 0)]
        }
        var result: [TimerBoundary] = []
        var date = end
        var phase = s.phase
        for _ in 0..<max(1, limit) {
            phase = phase == .focus ? .rest : .focus
            let length = phase == .focus ? cycle.focus : cycle.rest
            result.append(TimerBoundary(date: date, nextPhase: phase, nextLength: length))
            date = date.addingTimeInterval(length)
        }
        return result
    }

    /// 화면의 숫자가 다음에 바뀌는 시각. 이때 맞춰 갱신하면 1초 단위가 밀리거나 건너뛰지 않는다. (이전 앱의 B3)
    public func nextDisplayChange(after now: Date) -> Date? {
        guard let s = session else { return nil }
        switch s.status {
        case .paused:
            return nil
        case .running(let end):
            let remaining = end.timeIntervalSince(now)
            if remaining <= 0 { return now }
            // 표시는 올림이므로, 남은 시간이 다음 정수 아래로 내려가는 순간에 바뀐다.
            let shownSeconds = (remaining - TimeFormatter.epsilon).rounded(.up)
            return end.addingTimeInterval(-(shownSeconds - 1))
        case .finished(let end):
            let elapsed = now.timeIntervalSince(end)
            return end.addingTimeInterval(elapsed.rounded(.down) + 1)
        }
    }
}

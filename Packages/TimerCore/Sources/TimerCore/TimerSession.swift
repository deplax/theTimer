import Foundation

public struct RepeatCycle: Codable, Equatable, Sendable {
    public var focus: TimeInterval
    public var rest: TimeInterval

    public init(focus: TimeInterval, rest: TimeInterval) {
        self.focus = focus
        self.rest = rest
    }

    public static let pomodoro = RepeatCycle(focus: 25 * 60, rest: 5 * 60)
}

public enum CyclePhase: String, Codable, Sendable {
    case focus, rest
}

/// 타이머 하나의 상태. 남은 시간은 항상 이 값에서 계산하고, 따로 저장하지 않는다.
public struct TimerSession: Codable, Equatable, Sendable {
    public enum Status: Codable, Equatable, Sendable {
        /// `end`에 끝난다.
        case running(end: Date)
        /// 일시정지. 남은 시간을 고정해 둔다. (이전 앱의 B1: 일시정지 중에도 시간이 줄던 문제)
        case paused(remaining: TimeInterval)
        /// `end`에 끝났다. 초과 시간은 여기서부터 센다.
        case finished(end: Date)
    }

    public var status: Status
    /// 이번 구간의 전체 길이. 진행률 링에 쓴다.
    public var total: TimeInterval
    /// 최근 목록에 남길 표준 표기.
    public var canonical: String
    public var cycle: RepeatCycle?
    public var phase: CyclePhase
    public var completedFocusCount: Int

    public init(status: Status, total: TimeInterval, canonical: String,
                cycle: RepeatCycle? = nil, phase: CyclePhase = .focus, completedFocusCount: Int = 0) {
        self.status = status
        self.total = total
        self.canonical = canonical
        self.cycle = cycle
        self.phase = phase
        self.completedFocusCount = completedFocusCount
    }

    public var isRunning: Bool { if case .running = status { true } else { false } }
    public var isPaused: Bool { if case .paused = status { true } else { false } }
    public var isFinished: Bool { if case .finished = status { true } else { false } }

    public func remaining(at now: Date) -> TimeInterval {
        switch status {
        case .running(let end): max(0, end.timeIntervalSince(now))
        case .paused(let remaining): remaining
        case .finished: 0
        }
    }

    public func overtime(at now: Date) -> TimeInterval {
        if case .finished(let end) = status { return max(0, now.timeIntervalSince(end)) }
        return 0
    }

    /// 0(시작) ~ 1(끝).
    public func progress(at now: Date) -> Double {
        guard total > 0 else { return 1 }
        return min(1, max(0, 1 - remaining(at: now) / total))
    }
}

public enum TimerEvent: Equatable, Sendable {
    case finished
    case phaseStarted(CyclePhase)
}

/// 알림을 예약할 시점 하나.
public struct TimerBoundary: Equatable, Sendable {
    public let date: Date
    /// nil이면 타이머 종료, 아니면 이 구간이 시작된다.
    public let nextPhase: CyclePhase?
    public let nextLength: TimeInterval
}

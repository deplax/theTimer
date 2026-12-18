import Foundation

/// 집중·휴식 반복의 기본값(설정). 시작할 때 `TimerPlan`으로 바뀐다.
public struct RepeatCycle: Codable, Equatable, Sendable {
    public var focus: TimeInterval
    public var rest: TimeInterval

    public init(focus: TimeInterval, rest: TimeInterval) {
        self.focus = focus
        self.rest = rest
    }

    public static let pomodoro = RepeatCycle(focus: 25 * 60, rest: 5 * 60)

    public var plan: TimerPlan {
        TimerPlan(steps: [TimerStep(length: focus), TimerStep(length: rest, isRest: true)], rounds: nil)
    }
}

public enum CyclePhase: String, Codable, Sendable {
    case focus, rest
}

/// 루틴·인터벌·반복의 한 단계.
public struct TimerStep: Codable, Equatable, Hashable, Sendable {
    public var length: TimeInterval
    public var name: String?
    /// 휴식 단계. 색이 달라진다.
    public var isRest: Bool

    public init(length: TimeInterval, name: String? = nil, isRest: Bool = false) {
        self.length = length
        self.name = name
        self.isRest = isRest
    }
}

/// 단계를 차례로 진행하는 계획.
/// - 반복(뽀모도로): `25m/5m` → [집중, 휴식], 끝없이
/// - 인터벌: `30s/10s x8` → [운동, 휴식] × 8
/// - 루틴: `5m 준비 > 20m 운동 > 5m 정리` → 한 번
public struct TimerPlan: Codable, Equatable, Hashable, Sendable {
    public var steps: [TimerStep]
    /// nil이면 끝없이 반복한다.
    public var rounds: Int?

    public init(steps: [TimerStep], rounds: Int?) {
        self.steps = steps
        self.rounds = rounds
    }

    /// 끝이 있는 계획의 전체 길이.
    public var totalLength: TimeInterval? {
        rounds.map { TimeInterval($0) * steps.reduce(0) { $0 + $1.length } }
    }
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
        /// 스톱워치: `start`부터 센다.
        case counting(start: Date)
        /// 스톱워치 일시정지.
        case countPaused(elapsed: TimeInterval)
    }

    public var status: Status
    /// 이번 구간의 전체 길이. 진행률에 쓴다.
    public var total: TimeInterval
    /// 최근 목록에 남길 표준 표기(이름 포함).
    public var canonical: String
    /// 사용자가 붙인 이름. `25m 빨래` → "빨래"
    public var name: String?
    public var plan: TimerPlan?
    public var stepIndex: Int
    /// 지금까지 끝낸 라운드 수.
    public var round: Int
    public var completedFocusCount: Int
    /// 스톱워치 랩(누적 경과 시간).
    public var laps: [TimeInterval]

    public init(status: Status, total: TimeInterval, canonical: String, name: String? = nil,
                plan: TimerPlan? = nil, stepIndex: Int = 0, round: Int = 0, completedFocusCount: Int = 0,
                laps: [TimeInterval] = []) {
        self.status = status
        self.total = total
        self.canonical = canonical
        self.name = name
        self.plan = plan
        self.stepIndex = stepIndex
        self.round = round
        self.completedFocusCount = completedFocusCount
        self.laps = laps
    }

    public var isRunning: Bool {
        switch status {
        case .running, .counting: true
        default: false
        }
    }
    public var isPaused: Bool {
        switch status {
        case .paused, .countPaused: true
        default: false
        }
    }
    public var isFinished: Bool { if case .finished = status { true } else { false } }
    /// 정지해서 처음으로 되돌린 상태(멈춤 + 한 번도 흐르지 않음).
    public var isAtStart: Bool {
        switch status {
        case .paused(let remaining): stepIndex == 0 && remaining >= total - 0.5
        case .countPaused(let elapsed): elapsed == 0 && laps.isEmpty
        default: false
        }
    }
    public var isStopwatch: Bool {
        switch status {
        case .counting, .countPaused: true
        default: false
        }
    }

    public var currentStep: TimerStep? {
        guard let plan, plan.steps.indices.contains(stepIndex) else { return nil }
        return plan.steps[stepIndex]
    }

    public var phase: CyclePhase { currentStep?.isRest == true ? .rest : .focus }

    public func remaining(at now: Date) -> TimeInterval {
        switch status {
        case .running(let end): max(0, end.timeIntervalSince(now))
        case .paused(let remaining): remaining
        case .finished, .counting, .countPaused: 0
        }
    }

    /// 스톱워치의 경과 시간.
    public func elapsed(at now: Date) -> TimeInterval {
        switch status {
        case .counting(let start): max(0, now.timeIntervalSince(start))
        case .countPaused(let elapsed): elapsed
        default: max(0, total - remaining(at: now))
        }
    }

    public func overtime(at now: Date) -> TimeInterval {
        if case .finished(let end) = status { return max(0, now.timeIntervalSince(end)) }
        return 0
    }

    /// 0(시작) ~ 1(끝). 스톱워치는 1분마다 한 바퀴.
    public func progress(at now: Date) -> Double {
        if isStopwatch { return elapsed(at: now).truncatingRemainder(dividingBy: 60) / 60 }
        guard total > 0 else { return 1 }
        return min(1, max(0, 1 - remaining(at: now) / total))
    }

    /// 이 타이머가 끝나는 시각(일시정지·스톱워치·끝없는 반복이면 nil).
    public var finalEnd: Date? {
        guard case .running(let end) = status else { return nil }
        guard let plan else { return end }
        guard let rounds = plan.rounds else { return nil }
        var date = end
        var index = stepIndex + 1
        var round = self.round
        while true {
            if index >= plan.steps.count {
                index = 0
                round += 1
                if round >= rounds { return date }
            }
            date = date.addingTimeInterval(plan.steps[index].length)
            index += 1
        }
    }
}

public enum TimerEvent: Equatable, Sendable {
    case finished
    case stepStarted(index: Int, isRest: Bool)
}

/// 알림을 예약할 시점 하나.
public struct TimerBoundary: Equatable, Sendable {
    public let date: Date
    /// nil이면 타이머가 끝난다. 아니면 이 단계가 시작된다.
    public let nextStep: TimerStep?
}

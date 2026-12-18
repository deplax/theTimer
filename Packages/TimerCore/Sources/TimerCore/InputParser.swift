import Foundation

/// 입력창에 친 글 한 줄이 뜻하는 동작.
public enum TimerCommand: Equatable, Sendable {
    /// 지금부터 이만큼 센다. (`25`, `25m`, `1h 30m`, `1.5h`, `90s`, `1:30:00`, `25분`, `2d`)
    case duration(TimeInterval)
    /// 이 시각까지 센다. (`15:30`, `3pm`, `오후 3시`, `2027-01-01`, `12월 25일 오후 3시`)
    case until(Date)
    /// 지금 타이머에 더하거나 뺀다. (`+5`, `-1m`, `+1h`)
    case adjust(TimeInterval)
    /// 단계를 차례로 진행한다. (`25/5`, `pomo`, `30s/10s x8`, `5m 준비 > 20m 운동 > 5m 정리`)
    case plan(TimerPlan)
    /// 0부터 올라가며 센다. (`sw`, `stopwatch`, `스톱워치`)
    case stopwatch
    /// 캘린더의 다음 일정 시작까지. 앱이 시각을 찾아 `until`로 바꾼다. (`next`, `다음 일정`, `회의`)
    case nextEvent

    /// 집중·휴식 반복.
    public static func cycle(focus: TimeInterval, rest: TimeInterval, rounds: Int? = nil) -> TimerCommand {
        .plan(TimerPlan(steps: [TimerStep(length: focus), TimerStep(length: rest, isRest: true)], rounds: rounds))
    }
}

public struct ParsedInput: Equatable, Sendable {
    public let command: TimerCommand
    /// 최근 목록·즐겨찾기에 저장해서 다시 해석할 수 있는 표준 표기(이름 포함). `adjust`는 저장하지 않으므로 nil.
    public let canonical: String?
    /// 시간 뒤(또는 앞)에 붙인 이름. `25m 빨래` → "빨래"
    public let name: String?

    public init(command: TimerCommand, canonical: String?, name: String? = nil) {
        self.command = command
        self.canonical = canonical
        self.name = name
    }
}

public enum InputParser {
    /// 400일
    public static let maxDuration: TimeInterval = 400 * 86400

    public static let cycleKeywords: Set<String> = ["pomo", "pomodoro", "뽀모", "뽀모도로"]
    public static let stopwatchKeywords: Set<String> = ["sw", "stopwatch", "스톱워치", "스탑워치"]
    public static let nextEventKeywords: Set<String> = ["next", "meeting", "next event", "다음 일정", "일정", "회의", "미팅"]
    static let restNames: Set<String> = ["rest", "break", "휴식", "쉬기", "쉬는시간", "쉬는 시간"]

    public static func parse(
        _ raw: String,
        now: Date = .now,
        calendar: Calendar = .current,
        defaultCycle: RepeatCycle = .pomodoro
    ) -> ParsedInput? {
        let original = normalize(raw, lowercase: false)
        guard !original.isEmpty else { return nil }
        func core(_ text: String) -> ParsedInput? {
            parseCore(text.lowercased(), now: now, calendar: calendar, defaultCycle: defaultCycle)
        }
        if let parsed = core(original) { return parsed }

        // 이름 붙이기: 시간 + 이름, 또는 이름 + 시간
        let tokens = original.split(separator: " ").map(String.init)
        guard tokens.count > 1 else { return nil }
        for k in stride(from: tokens.count - 1, through: 1, by: -1) {
            if let parsed = core(tokens[0..<k].joined(separator: " ")),
               let named = named(parsed, tokens[k...].joined(separator: " ")) {
                return named
            }
        }
        for k in 1..<tokens.count {
            if let parsed = core(tokens[k...].joined(separator: " ")),
               let named = named(parsed, tokens[0..<k].joined(separator: " ")) {
                return named
            }
        }
        return nil
    }

    private static func named(_ parsed: ParsedInput, _ name: String) -> ParsedInput? {
        if case .adjust = parsed.command { return nil }
        // 이름 자리에 시간이 있으면 이름이 아니다. (`회의 25m`은 "회의"까지가 아니라 25분짜리 "회의")
        let lowered = name.lowercased()
        guard parseDuration(lowered) == nil, clockParts(lowered) == nil else { return nil }
        guard name.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        let name = String(name.prefix(40))
        return ParsedInput(command: parsed.command, canonical: (parsed.canonical ?? "") + " " + name, name: name)
    }

    /// 이름 없이 해석한다. 실패하면 한글 자판 상태로 친 영문(예: "1ㅗ30ㅡ")을 되돌려서 다시 시도한다.
    private static func parseCore(_ text: String, now: Date, calendar: Calendar, defaultCycle: RepeatCycle) -> ParsedInput? {
        if let parsed = parseNormalized(text, now: now, calendar: calendar, defaultCycle: defaultCycle) {
            return parsed
        }
        if KoreanKeyboard.containsHangul(text) {
            let converted = normalize(KoreanKeyboard.toQwerty(text), lowercase: true)
            if converted != text {
                return parseNormalized(converted, now: now, calendar: calendar, defaultCycle: defaultCycle)
            }
        }
        return nil
    }

    static func normalize(_ raw: String, lowercase: Bool = true) -> String {
        var s = lowercase ? raw.lowercased() : raw
        // 전각 숫자·기호를 반각으로 바꾼다.
        s = s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s
        s = s.replacingOccurrences(of: "：", with: ":")
        let parts = s.split(whereSeparator: { $0.isWhitespace })
        return parts.joined(separator: " ")
    }

    private static let roundsRegex = try! NSRegularExpression(pattern: #"^(.*?)\s*[x×*]\s*(\d{1,3})$"#)

    private static func parseNormalized(
        _ text: String, now: Date, calendar: Calendar, defaultCycle: RepeatCycle
    ) -> ParsedInput? {
        if stopwatchKeywords.contains(text) {
            return ParsedInput(command: .stopwatch, canonical: "stopwatch")
        }
        if nextEventKeywords.contains(text) {
            return ParsedInput(command: .nextEvent, canonical: "next")
        }

        // 반복 횟수: `25/5 x4`, `30s/10s ×8`
        var body = text
        var rounds: Int?
        let ns = text as NSString
        if let m = roundsRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
            let n = Int(ns.substring(with: m.range(at: 2)))!
            guard n >= 1 else { return nil }
            body = ns.substring(with: m.range(at: 1))
            rounds = n
        }

        if cycleKeywords.contains(body) {
            let plan = TimerPlan(steps: defaultCycle.plan.steps, rounds: rounds)
            return ParsedInput(command: .plan(plan), canonical: planCanonical(plan))
        }

        if body.contains(">") || body.contains("→") || body.contains(",") {
            let parts = body.split(omittingEmptySubsequences: false, whereSeparator: { $0 == ">" || $0 == "→" || $0 == "," })
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard !parts.isEmpty, !parts.contains(where: \.isEmpty) else { return nil }
            var steps: [TimerStep] = []
            for part in parts {
                guard let step = parseStep(part) else { return nil }
                steps.append(step)
            }
            let plan = TimerPlan(steps: steps, rounds: rounds ?? 1)
            return ParsedInput(command: .plan(plan), canonical: planCanonical(plan))
        }

        if body.contains("/") {
            let parts = body.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let focus = parseDuration(String(parts[0]).trimmingCharacters(in: .whitespaces)),
                  let rest = parseDuration(String(parts[1]).trimmingCharacters(in: .whitespaces))
            else { return nil }
            let plan = TimerPlan(steps: [TimerStep(length: focus), TimerStep(length: rest, isRest: true)],
                                 rounds: rounds)
            return ParsedInput(command: .plan(plan), canonical: planCanonical(plan))
        }

        if let rounds {
            // `20m x3` → 같은 길이를 세 번
            guard let length = parseDuration(body) else { return nil }
            let plan = TimerPlan(steps: [TimerStep(length: length)], rounds: rounds)
            return ParsedInput(command: .plan(plan), canonical: planCanonical(plan))
        }

        if let sign = text.first, sign == "+" || sign == "-" {
            let body = text.dropFirst().trimmingCharacters(in: .whitespaces)
            guard let amount = parseDuration(body) else { return nil }
            return ParsedInput(command: .adjust(sign == "+" ? amount : -amount), canonical: nil)
        }

        if let (target, canonical) = parseDate(text, now: now, calendar: calendar) {
            return ParsedInput(command: .until(target), canonical: canonical)
        }

        if let target = parseClock(text, now: now, calendar: calendar) {
            let comps = calendar.dateComponents([.hour, .minute], from: target)
            let canonical = String(format: "%d:%02d", comps.hour ?? 0, comps.minute ?? 0)
            return ParsedInput(command: .until(target), canonical: canonical)
        }

        if let duration = parseDuration(text) {
            return ParsedInput(command: .duration(duration), canonical: durationCanonical(duration))
        }
        return nil
    }

    /// 루틴의 한 단계: `5m`, `5m 준비`, `준비 5m`, `5m 휴식`
    static func parseStep(_ text: String) -> TimerStep? {
        if let d = parseDuration(text) { return TimerStep(length: d) }
        let tokens = text.split(separator: " ").map(String.init)
        guard tokens.count > 1 else { return nil }
        for k in stride(from: tokens.count - 1, through: 1, by: -1) {
            if let d = parseDuration(tokens[0..<k].joined(separator: " ")) {
                return step(d, tokens[k...].joined(separator: " "))
            }
        }
        for k in 1..<tokens.count {
            if let d = parseDuration(tokens[k...].joined(separator: " ")) {
                return step(d, tokens[0..<k].joined(separator: " "))
            }
        }
        return nil
    }

    private static func step(_ length: TimeInterval, _ name: String) -> TimerStep {
        TimerStep(length: length, name: String(name.prefix(30)), isRest: restNames.contains(name))
    }

    // MARK: - Duration

    private static let hmsRegex = try! NSRegularExpression(pattern: #"^(\d{1,3}):([0-5]\d):([0-5]\d)$"#)
    private static let tokenRegex = try! NSRegularExpression(
        pattern: #"^\s*(\d+(?:\.\d+)?)\s*(days|day|d|일|hours|hour|hrs|hr|h|시간|minutes|minute|mins|min|m|분|seconds|second|secs|sec|s|초)?"#
    )

    /// 시간 길이를 초 단위로 해석한다. 단위 없는 숫자 하나는 분으로 본다.
    /// 단위는 일 → 시 → 분 → 초 순서로만 올 수 있고, 마지막의 단위 없는 숫자는 앞 단위의 한 단계 아래로 본다(`1h30` = 1시간 30분).
    public static func parseDuration(_ text: String) -> TimeInterval? {
        let s = text.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        let ns = s as NSString

        if let m = hmsRegex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
            let h = Double(ns.substring(with: m.range(at: 1)))!
            let mi = Double(ns.substring(with: m.range(at: 2)))!
            let se = Double(ns.substring(with: m.range(at: 3)))!
            return validDuration(h * 3600 + mi * 60 + se)
        }

        var total: Double = 0
        var lastRank = 0   // 0: 아직 없음, 1: 초, 2: 분, 3: 시, 4: 일
        var cursor = 0
        var sawUnitless = false
        while cursor < ns.length {
            let range = NSRange(location: cursor, length: ns.length - cursor)
            guard let m = tokenRegex.firstMatch(in: s, range: range), m.range.length > 0 else { return nil }
            guard !sawUnitless else { return nil }   // 단위 없는 숫자는 맨 끝에만
            let value = Double(ns.substring(with: m.range(at: 1)))!
            let rank: Int
            if m.range(at: 2).location != NSNotFound {
                rank = unitRank(ns.substring(with: m.range(at: 2)))
            } else {
                sawUnitless = true
                switch lastRank {
                case 0: rank = 2      // "25" → 25분
                case 4: rank = 3      // "1d5" → 5시간
                case 3: rank = 2      // "1h30" → 30분
                case 2: rank = 1      // "1m30" → 30초
                default: return nil   // "10s5" 같은 건 거부
                }
            }
            if lastRank != 0 && rank >= lastRank { return nil }
            lastRank = rank
            total += value * [0, 1, 60, 3600, 86400][rank]
            cursor = m.range.location + m.range.length
        }
        return validDuration(total)
    }

    private static func unitRank(_ unit: String) -> Int {
        switch unit {
        case "days", "day", "d", "일": return 4
        case "hours", "hour", "hrs", "hr", "h", "시간": return 3
        case "minutes", "minute", "mins", "min", "m", "분": return 2
        default: return 1
        }
    }

    private static func validDuration(_ seconds: Double) -> TimeInterval? {
        let rounded = seconds.rounded()
        guard rounded >= 1, rounded <= maxDuration else { return nil }
        return rounded
    }

    // MARK: - Date (D-day)

    private static let isoDateRegex = try! NSRegularExpression(
        pattern: #"^(\d{4})[-./](\d{1,2})[-./](\d{1,2})(?:\s+(.+))?$"#)
    private static let monthDayRegex = try! NSRegularExpression(
        pattern: #"^(\d{1,2})-(\d{1,2})(?:\s+(.+))?$"#)
    private static let koreanDateRegex = try! NSRegularExpression(
        pattern: #"^(?:(\d{4})\s*년\s*)?(\d{1,2})\s*월\s*(\d{1,2})\s*일(?:\s*(.+))?$"#)

    /// 날짜(와 시각)까지. `2027-01-01`, `12-25 9am`, `12월 25일 오후 3시`. 해가 없고 지난 날짜면 내년.
    static func parseDate(_ text: String, now: Date, calendar: Calendar) -> (Date, String)? {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        var year: Int?, month: Int, day: Int, timeText: String?
        if let m = isoDateRegex.firstMatch(in: text, range: full) {
            year = Int(group(m, 1)!); month = Int(group(m, 2)!)!; day = Int(group(m, 3)!)!; timeText = group(m, 4)
        } else if let m = koreanDateRegex.firstMatch(in: text, range: full) {
            year = group(m, 1).flatMap(Int.init); month = Int(group(m, 2)!)!; day = Int(group(m, 3)!)!
            timeText = group(m, 4)
        } else if let m = monthDayRegex.firstMatch(in: text, range: full) {
            month = Int(group(m, 1)!)!; day = Int(group(m, 2)!)!; timeText = group(m, 3)
        } else {
            return nil
        }
        var hour = 0, minute = 0
        if let timeText {
            guard let parts = clockParts(timeText) else { return nil }
            switch parts.meridiem {
            case .am?: hour = parts.hour % 12
            case .pm?: hour = parts.hour % 12 + 12
            case nil: hour = parts.hour
            }
            minute = parts.minute
            guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        }
        func make(_ y: Int) -> Date? {
            var comps = DateComponents(year: y, month: month, day: day, hour: hour, minute: minute)
            comps.calendar = calendar
            guard comps.isValidDate(in: calendar), let date = calendar.date(from: comps) else { return nil }
            return date
        }
        let target: Date
        if let year {
            guard let d = make(year), d > now else { return nil }
            target = d
        } else {
            let thisYear = calendar.component(.year, from: now)
            guard let d = make(thisYear).flatMap({ $0 > now ? $0 : nil }) ?? make(thisYear + 1) else { return nil }
            target = d
        }
        guard target.timeIntervalSince(now) <= maxDuration else { return nil }
        let c = calendar.dateComponents([.year, .month, .day], from: target)
        var canonical = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        if hour != 0 || minute != 0 { canonical += String(format: " %d:%02d", hour, minute) }
        return (target, canonical)
    }

    // MARK: - Clock

    private static let koreanClockRegex = try! NSRegularExpression(
        pattern: #"^(오전|오후)?\s*(\d{1,2})\s*시(?:\s*(\d{1,2})\s*분|\s*(반))?$"#
    )
    private static let meridiemClockRegex = try! NSRegularExpression(
        pattern: #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.|a|p)$"#
    )
    private static let plainClockRegex = try! NSRegularExpression(pattern: #"^(\d{1,2}):(\d{2})$"#)

    enum Meridiem { case am, pm }

    static func clockParts(_ text: String) -> (hour: Int, minute: Int, meridiem: Meridiem?)? {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        if let m = koreanClockRegex.firstMatch(in: text, range: full) {
            let meridiem: Meridiem? = group(m, 1).map { $0 == "오전" ? .am : .pm }
            let minute = group(m, 4) != nil ? 30 : Int(group(m, 3) ?? "0")!
            return (Int(group(m, 2)!)!, minute, meridiem)
        }
        if let m = meridiemClockRegex.firstMatch(in: text, range: full) {
            let meridiem: Meridiem = group(m, 3)!.hasPrefix("a") ? .am : .pm
            return (Int(group(m, 1)!)!, Int(group(m, 2) ?? "0")!, meridiem)
        }
        if let m = plainClockRegex.firstMatch(in: text, range: full) {
            return (Int(group(m, 1)!)!, Int(group(m, 2)!)!, nil)
        }
        return nil
    }

    static func parseClock(_ text: String, now: Date, calendar: Calendar) -> Date? {
        guard let parts = clockParts(text) else { return nil }
        return resolve(hour: parts.hour, minute: parts.minute, meridiem: parts.meridiem, now: now, calendar: calendar)
    }

    /// 오전/오후가 없고 시가 1~12면 오전·오후 중 더 가까운 미래 시각을 고른다.
    /// (오후 2시에 "3:30"을 치면 03:30이 아니라 15:30)
    static func resolve(hour: Int, minute: Int, meridiem: Meridiem?, now: Date, calendar: Calendar) -> Date? {
        guard (0...59).contains(minute) else { return nil }
        var candidates: [Int]
        switch meridiem {
        case .am?:
            guard (1...12).contains(hour) else { return nil }
            candidates = [hour % 12]
        case .pm?:
            guard (1...12).contains(hour) else { return nil }
            candidates = [hour % 12 + 12]
        case nil:
            guard (0...23).contains(hour) else { return nil }
            candidates = (1...12).contains(hour) ? [hour % 12, hour % 12 + 12] : [hour]
        }
        let dates = candidates.compactMap { h in
            calendar.nextDate(after: now, matching: DateComponents(hour: h, minute: minute, second: 0),
                              matchingPolicy: .nextTime)
        }
        return dates.min()
    }

    // MARK: - Canonical

    /// `1h 30m`, `25m`, `45s`, `1m 30s`, `2d 3h` 같은 표준 표기.
    public static func durationCanonical(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let d = total / 86400, h = (total % 86400) / 3600, m = (total % 3600) / 60, s = total % 60
        var parts: [String] = []
        if d > 0 { parts.append("\(d)d") }
        if h > 0 { parts.append("\(h)h") }
        if m > 0 { parts.append("\(m)m") }
        if s > 0 { parts.append("\(s)s") }
        return parts.isEmpty ? "0m" : parts.joined(separator: " ")
    }

    static func compact(_ seconds: TimeInterval) -> String {
        durationCanonical(seconds).replacingOccurrences(of: " ", with: "")
    }

    public static func planCanonical(_ plan: TimerPlan) -> String {
        let steps = plan.steps
        let rounds = plan.rounds.map { " x\($0)" } ?? ""
        // 이름 없는 [집중, 휴식] 두 단계는 `25m/5m`
        if steps.count == 2, steps[0].name == nil, steps[1].name == nil, !steps[0].isRest, steps[1].isRest {
            return "\(compact(steps[0].length))/\(compact(steps[1].length))" + rounds
        }
        if steps.count == 1, let rounds = plan.rounds, steps[0].name == nil {
            return "\(compact(steps[0].length)) x\(rounds)"
        }
        let body = steps.map { step in
            [compact(step.length), step.name].compactMap { $0 }.joined(separator: " ")
        }.joined(separator: " > ")
        return body + (plan.rounds == 1 ? "" : rounds)
    }

    static func cycleCanonical(_ focus: TimeInterval, _ rest: TimeInterval) -> String {
        "\(compact(focus))/\(compact(rest))"
    }
}

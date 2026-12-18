import Foundation

/// 입력창에 친 글 한 줄이 뜻하는 동작.
public enum TimerCommand: Equatable, Sendable {
    /// 지금부터 이만큼 센다. (`25`, `25m`, `1h 30m`, `1.5h`, `90s`, `1:30:00`, `25분`)
    case duration(TimeInterval)
    /// 이 시각까지 센다. (`15:30`, `3pm`, `3:30pm`, `오후 3시`, `15시 30분`)
    case until(Date)
    /// 지금 타이머에 더하거나 뺀다. (`+5`, `-1m`, `+1h`)
    case adjust(TimeInterval)
    /// 집중·휴식을 번갈아 반복한다. (`25/5`, `50m/10m`, `pomo`)
    case cycle(focus: TimeInterval, rest: TimeInterval)
}

public struct ParsedInput: Equatable, Sendable {
    public let command: TimerCommand
    /// 최근 목록·즐겨찾기에 저장해서 다시 해석할 수 있는 표준 표기. `adjust`는 저장하지 않으므로 nil.
    public let canonical: String?

    public init(command: TimerCommand, canonical: String?) {
        self.command = command
        self.canonical = canonical
    }
}

public enum InputParser {
    /// 99:59:59
    public static let maxDuration: TimeInterval = 100 * 3600 - 1

    public static let cycleKeywords: Set<String> = ["pomo", "pomodoro", "뽀모", "뽀모도로"]

    public static func parse(
        _ raw: String,
        now: Date = .now,
        calendar: Calendar = .current,
        defaultCycle: RepeatCycle = .pomodoro
    ) -> ParsedInput? {
        let text = normalize(raw)
        guard !text.isEmpty else { return nil }
        if let parsed = parseNormalized(text, now: now, calendar: calendar, defaultCycle: defaultCycle) {
            return parsed
        }
        // 한글 자판 상태로 친 영문(예: "1ㅗ30ㅡ")을 되돌려서 다시 시도한다.
        if KoreanKeyboard.containsHangul(text) {
            let converted = normalize(KoreanKeyboard.toQwerty(text))
            if converted != text {
                return parseNormalized(converted, now: now, calendar: calendar, defaultCycle: defaultCycle)
            }
        }
        return nil
    }

    static func normalize(_ raw: String) -> String {
        var s = raw.lowercased()
        // 전각 숫자·기호를 반각으로 바꾼다.
        s = s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s
        s = s.replacingOccurrences(of: "：", with: ":")
        let parts = s.split(whereSeparator: { $0.isWhitespace })
        return parts.joined(separator: " ")
    }

    private static func parseNormalized(
        _ text: String, now: Date, calendar: Calendar, defaultCycle: RepeatCycle
    ) -> ParsedInput? {
        if cycleKeywords.contains(text) {
            return ParsedInput(command: .cycle(focus: defaultCycle.focus, rest: defaultCycle.rest),
                               canonical: cycleCanonical(defaultCycle.focus, defaultCycle.rest))
        }

        if text.contains("/") {
            let parts = text.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let focus = parseDuration(String(parts[0]).trimmingCharacters(in: .whitespaces)),
                  let rest = parseDuration(String(parts[1]).trimmingCharacters(in: .whitespaces))
            else { return nil }
            return ParsedInput(command: .cycle(focus: focus, rest: rest), canonical: cycleCanonical(focus, rest))
        }

        if let sign = text.first, sign == "+" || sign == "-" {
            let body = text.dropFirst().trimmingCharacters(in: .whitespaces)
            guard let amount = parseDuration(body) else { return nil }
            return ParsedInput(command: .adjust(sign == "+" ? amount : -amount), canonical: nil)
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

    // MARK: - Duration

    private static let hmsRegex = try! NSRegularExpression(pattern: #"^(\d{1,2}):([0-5]\d):([0-5]\d)$"#)
    private static let tokenRegex = try! NSRegularExpression(
        pattern: #"^\s*(\d+(?:\.\d+)?)\s*(hours|hour|hrs|hr|h|시간|minutes|minute|mins|min|m|분|seconds|second|secs|sec|s|초)?"#
    )

    /// 시간 길이를 초 단위로 해석한다. 단위 없는 숫자 하나는 분으로 본다.
    /// 단위는 시 → 분 → 초 순서로만 올 수 있고, 마지막의 단위 없는 숫자는 앞 단위의 한 단계 아래로 본다(`1h30` = 1시간 30분).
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
        var lastRank = 0   // 0: 아직 없음, 1: 초, 2: 분, 3: 시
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
                case 3: rank = 2      // "1h30" → 30분
                case 2: rank = 1      // "1m30" → 30초
                default: return nil   // "10s5" 같은 건 거부
                }
            }
            if lastRank != 0 && rank >= lastRank { return nil }
            lastRank = rank
            total += value * (rank == 3 ? 3600 : rank == 2 ? 60 : 1)
            cursor = m.range.location + m.range.length
        }
        return validDuration(total)
    }

    private static func unitRank(_ unit: String) -> Int {
        switch unit {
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

    // MARK: - Clock

    private static let koreanClockRegex = try! NSRegularExpression(
        pattern: #"^(오전|오후)?\s*(\d{1,2})\s*시(?:\s*(\d{1,2})\s*분|\s*(반))?$"#
    )
    private static let meridiemClockRegex = try! NSRegularExpression(
        pattern: #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.|a|p)$"#
    )
    private static let plainClockRegex = try! NSRegularExpression(pattern: #"^(\d{1,2}):(\d{2})$"#)

    enum Meridiem { case am, pm }

    static func parseClock(_ text: String, now: Date, calendar: Calendar) -> Date? {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }

        if let m = koreanClockRegex.firstMatch(in: text, range: full) {
            let meridiem: Meridiem? = group(m, 1).map { $0 == "오전" ? .am : .pm }
            let hour = Int(group(m, 2)!)!
            let minute = group(m, 4) != nil ? 30 : Int(group(m, 3) ?? "0")!
            return resolve(hour: hour, minute: minute, meridiem: meridiem, now: now, calendar: calendar)
        }
        if let m = meridiemClockRegex.firstMatch(in: text, range: full) {
            let hour = Int(group(m, 1)!)!
            let minute = Int(group(m, 2) ?? "0")!
            let meridiem: Meridiem = group(m, 3)!.hasPrefix("a") ? .am : .pm
            return resolve(hour: hour, minute: minute, meridiem: meridiem, now: now, calendar: calendar)
        }
        if let m = plainClockRegex.firstMatch(in: text, range: full) {
            return resolve(hour: Int(group(m, 1)!)!, minute: Int(group(m, 2)!)!, meridiem: nil,
                           now: now, calendar: calendar)
        }
        return nil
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

    /// `1h 30m`, `25m`, `45s`, `1m 30s` 같은 표준 표기.
    public static func durationCanonical(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h)h") }
        if m > 0 { parts.append("\(m)m") }
        if s > 0 { parts.append("\(s)s") }
        return parts.isEmpty ? "0m" : parts.joined(separator: " ")
    }

    static func cycleCanonical(_ focus: TimeInterval, _ rest: TimeInterval) -> String {
        "\(durationCanonical(focus).replacingOccurrences(of: " ", with: ""))/\(durationCanonical(rest).replacingOccurrences(of: " ", with: ""))"
    }
}

import Foundation

/// 숫자 표시 형식. 보일 단위의 범위(가장 큰 단위 ~ 가장 작은 단위)와 꾸밈을 고른다.
/// - 기본: `9:30`, `1:05:00`, `2d 3:00:00`
/// - 시·분만: `1:05`   · 분만: `65′`   · 초만: `3930″`
/// - 밀리초: `9:30.250`   · 앞자리 0: `09:30`   · 단위 글자: `1h 05m`
public struct TimeFormat: Codable, Hashable, Sendable {
    public enum Unit: Int, Codable, CaseIterable, Comparable, Sendable {
        case seconds = 0, minutes, hours, days

        public static func < (a: Unit, b: Unit) -> Bool { a.rawValue < b.rawValue }

        public var seconds: Int {
            switch self {
            case .seconds: 1
            case .minutes: 60
            case .hours: 3600
            case .days: 86400
            }
        }
    }

    /// 넘치는 값은 이 단위에 모인다. (분이 가장 크면 2시간은 `120′`)
    public var largest: Unit
    public var smallest: Unit
    /// 초 아래 자릿수 0~3. 가장 작은 단위가 초일 때만 쓴다.
    public var fractionDigits: Int
    /// 맨 앞 숫자도 두 자리로. `1:00` → `01:00`
    public var padLeading: Bool
    /// 맨 앞 단위가 0이면 감춘다. (`0:09:30` → `9:30`, 단위는 두 개까지만 줄인다)
    public var hideZeroLeading: Bool
    /// `1:05` 대신 `1h 05m`
    public var unitLabels: Bool
    /// 남은 시간이 가장 작은 단위 하나보다 적어지면 한 단위 아래로 내려간다. (`1′` → `59″`, `1h` → `59′`)
    public var followUnits: Bool
    /// 한 단위만 보일 때 붙는 기호를 뺀다. (`25′` → `25`, `40″` → `40`)
    public var hideUnitMarks: Bool

    public init(largest: Unit = .days, smallest: Unit = .seconds, fractionDigits: Int = 0,
                padLeading: Bool = false, hideZeroLeading: Bool = true, unitLabels: Bool = false,
                followUnits: Bool = true, hideUnitMarks: Bool = false) {
        self.largest = max(largest, smallest)
        self.smallest = min(largest, smallest)
        self.fractionDigits = min(3, max(0, fractionDigits))
        self.padLeading = padLeading
        self.hideZeroLeading = hideZeroLeading
        self.unitLabels = unitLabels
        self.followUnits = followUnits
        self.hideUnitMarks = hideUnitMarks
    }

    private enum CodingKeys: String, CodingKey {
        case largest, smallest, fractionDigits, padLeading, hideZeroLeading, unitLabels, followUnits, hideUnitMarks
    }

    /// 예전에 저장한 형식(새 항목 없음)도 읽는다.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(largest: try c.decodeIfPresent(Unit.self, forKey: .largest) ?? .days,
                  smallest: try c.decodeIfPresent(Unit.self, forKey: .smallest) ?? .seconds,
                  fractionDigits: try c.decodeIfPresent(Int.self, forKey: .fractionDigits) ?? 0,
                  padLeading: try c.decodeIfPresent(Bool.self, forKey: .padLeading) ?? false,
                  hideZeroLeading: try c.decodeIfPresent(Bool.self, forKey: .hideZeroLeading) ?? true,
                  unitLabels: try c.decodeIfPresent(Bool.self, forKey: .unitLabels) ?? false,
                  followUnits: try c.decodeIfPresent(Bool.self, forKey: .followUnits) ?? true,
                  hideUnitMarks: try c.decodeIfPresent(Bool.self, forKey: .hideUnitMarks) ?? false)
    }

    /// 남은 시간에 맞춘 형식. 가장 작은 단위 하나보다 적게 남으면 그 아래 단위 하나만 보인다.
    /// (분·시분 → 59초부터 `59″`, 시만 → 59분부터 `59′`, 다시 59초부터 `59″`)
    public func following(_ remaining: TimeInterval) -> TimeFormat {
        guard followUnits else { return self }
        var f = self
        let shown = TimeFormatter.shownSeconds(remaining: remaining)
        while f.smallest > .seconds, shown < f.smallest.seconds,
              let lower = Unit(rawValue: f.smallest.rawValue - 1) {
            f.largest = lower
            f.smallest = lower
        }
        return f
    }

    public static let standard = TimeFormat()

    /// 실제로 쓰는 초 아래 자릿수.
    public var effectiveFractionDigits: Int { smallest == .seconds ? fractionDigits : 0 }

    /// 화면 숫자가 바뀌는 간격(초).
    public var granularity: TimeInterval {
        let digits = effectiveFractionDigits
        return digits > 0 ? pow(10, -Double(digits)) : TimeInterval(smallest.seconds)
    }

    var units: [Unit] { Unit.allCases.filter { $0 >= smallest && $0 <= largest }.reversed() }
}

public enum TimeFormatter {
    /// 부동소수점 오차 때문에 30:00이 30:01로 보이지 않게 한다.
    static let epsilon: TimeInterval = 0.0005

    /// 남은 시간은 올림한다. 25분을 시작한 직후에 24:59가 아니라 25:00이 보인다. (이전 앱의 B3)
    public static func shownSeconds(remaining: TimeInterval) -> Int {
        max(0, Int((remaining - epsilon).rounded(.up)))
    }

    /// 남은 시간. 보이는 가장 작은 단위로 올림한다(분만 보이면 9분 30초는 `10′`).
    public static func countdown(_ remaining: TimeInterval, format: TimeFormat = .standard) -> String {
        let format = format.following(remaining)
        return render(ticks(remaining, format: format, roundUp: true), format: format)
    }

    /// 지난 시간(스톱워치). 내림.
    public static func elapsed(_ elapsed: TimeInterval, format: TimeFormat = .standard) -> String {
        render(ticks(elapsed, format: format, roundUp: false), format: format)
    }

    /// 끝난 뒤 지난 시간. `+0:42`
    public static func overtime(_ elapsed: TimeInterval, format: TimeFormat = .standard) -> String {
        "+" + render(ticks(elapsed, format: format, roundUp: false), format: format)
    }

    /// 가장 작은 표시 단위(granularity)의 개수.
    static func ticks(_ value: TimeInterval, format: TimeFormat, roundUp: Bool) -> Int {
        let g = format.granularity
        let raw = roundUp ? ((value - epsilon) / g).rounded(.up) : ((value + epsilon) / g).rounded(.down)
        return max(0, Int(min(raw, 1e15)))
    }

    static func render(_ ticks: Int, format: TimeFormat) -> String {
        let digits = format.effectiveFractionDigits
        var fraction = 0
        var rest: Int
        if digits > 0 {
            let scale = Int(pow(10, Double(digits)))
            fraction = ticks % scale
            rest = ticks / scale
        } else {
            rest = ticks * format.smallest.seconds
        }

        // 단위별 값. 가장 큰 단위에 넘치는 값을 모은다.
        var units = format.units
        var values: [Int] = []
        for unit in units {
            values.append(rest / unit.seconds)
            rest %= unit.seconds
        }
        if format.hideZeroLeading {
            let keep = min(2, units.count)
            while units.count > keep, values.first == 0 {
                units.removeFirst()
                values.removeFirst()
            }
        }

        let fractionText = digits > 0 ? "." + String(format: "%0\(digits)d", fraction) : ""

        if format.unitLabels {
            let parts = zip(units, values).enumerated().map { i, pair in
                let (unit, value) = pair
                let number = (i == 0 && !format.padLeading) || unit == .days ? "\(value)" : String(format: "%02d", value)
                let suffix = unit == .seconds ? fractionText + "s" : symbol(unit)
                return number + suffix
            }
            return parts.joined(separator: " ")
        }

        if units.count == 1, let unit = units.first, let value = values.first {
            let number = format.padLeading ? String(format: "%02d", value) : "\(value)"
            if format.hideUnitMarks { return number + fractionText }
            switch unit {
            case .days: return number + "d"
            case .hours: return number + "h"
            case .minutes: return number + "′"
            case .seconds: return number + fractionText + (digits > 0 ? "" : "″")
            }
        }

        // 일은 `2d` 로 앞에 붙이고, 나머지는 콜론으로 잇는다.
        var text = ""
        var clockUnits = Array(zip(units, values))
        if let first = clockUnits.first, first.0 == .days {
            text = "\(first.1)d "
            clockUnits.removeFirst()
        }
        let clock = clockUnits.enumerated().map { i, pair in
            (i == 0 && text.isEmpty && !format.padLeading) ? "\(pair.1)" : String(format: "%02d", pair.1)
        }
        return text + clock.joined(separator: ":") + fractionText
    }

    private static func symbol(_ unit: TimeFormat.Unit) -> String {
        switch unit {
        case .days: "d"
        case .hours: "h"
        case .minutes: "m"
        case .seconds: "s"
        }
    }

    public static func clock(_ totalSeconds: Int) -> String {
        countdown(TimeInterval(totalSeconds))
    }

    /// VoiceOver용. 문장은 앱 쪽에서 지역화한다.
    public static func components(_ totalSeconds: Int) -> (hours: Int, minutes: Int, seconds: Int) {
        (totalSeconds / 3600, (totalSeconds % 3600) / 60, totalSeconds % 60)
    }
}

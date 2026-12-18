import Foundation

public enum DisplayStyle: String, Codable, CaseIterable, Sendable {
    /// `24:13`, `1:24:13`
    case standard
    /// `25′`
    case minutes
    /// `1453`
    case seconds
}

public enum TimeFormatter {
    /// 부동소수점 오차 때문에 30:00이 30:01로 보이지 않게 한다.
    static let epsilon: TimeInterval = 0.0005

    /// 남은 시간은 올림한다. 25분을 시작한 직후에 24:59가 아니라 25:00이 보인다. (이전 앱의 B3)
    public static func shownSeconds(remaining: TimeInterval) -> Int {
        max(0, Int((remaining - epsilon).rounded(.up)))
    }

    /// 표시 형식이 시간 단위에 따라 바뀌지 않는다. 1시간이 넘으면 `1:05:00`처럼 시를 덧붙인다. (이전 앱의 B4)
    public static func countdown(_ remaining: TimeInterval, style: DisplayStyle) -> String {
        let total = shownSeconds(remaining: remaining)
        switch style {
        case .standard: return clock(total)
        case .minutes: return "\((total + 59) / 60)′"
        case .seconds: return "\(total)"
        }
    }

    /// 끝난 뒤 지난 시간. `+0:42`
    public static func overtime(_ elapsed: TimeInterval, style: DisplayStyle) -> String {
        let total = max(0, Int((elapsed + epsilon).rounded(.down)))
        switch style {
        case .standard: return "+" + clock(total)
        case .minutes: return "+\(total / 60)′"
        case .seconds: return "+\(total)"
        }
    }

    public static func clock(_ totalSeconds: Int) -> String {
        let h = totalSeconds / 3600, m = (totalSeconds % 3600) / 60, s = totalSeconds % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    /// VoiceOver용. "24 minutes 13 seconds" 식의 문장은 앱 쪽에서 지역화한다.
    public static func components(_ totalSeconds: Int) -> (hours: Int, minutes: Int, seconds: Int) {
        (totalSeconds / 3600, (totalSeconds % 3600) / 60, totalSeconds % 60)
    }
}

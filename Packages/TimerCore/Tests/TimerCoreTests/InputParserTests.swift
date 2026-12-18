import Foundation
import Testing
@testable import TimerCore

private var seoul: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return c
}

private func at(_ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
    seoul.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: hour, minute: minute, second: second))!
}

private func hm(_ date: Date) -> (Int, Int, Int) {
    let c = seoul.dateComponents([.day, .hour, .minute], from: date)
    return (c.day!, c.hour!, c.minute!)
}

private func duration(_ s: String) -> TimeInterval? {
    guard case .duration(let d)? = InputParser.parse(s, now: at(14, 0), calendar: seoul)?.command else { return nil }
    return d
}

@Suite struct DurationParsing {
    @Test(arguments: [
        ("25", 1500.0), ("25m", 1500), ("25 min", 1500), ("25분", 1500),
        ("1h", 3600), ("1h 30m", 5400), ("1h30m", 5400), ("1h30", 5400), ("1시간 30분", 5400),
        ("1.5h", 5400), ("1.5", 90), ("90s", 90), ("30초", 30), ("1m30", 90), ("1m 30s", 90),
        ("1:30:00", 5400), ("  2H  ", 7200), ("２５", 1500),
    ])
    func accepts(_ input: String, _ expected: TimeInterval) {
        #expect(duration(input) == expected)
    }

    @Test(arguments: ["", "abc", "5m garbage", "0", "0m", "30m 1h", "10s5", "1h 1h", "100h", "m", "-", "+", "1..5h"])
    func rejects(_ input: String) {
        #expect(InputParser.parse(input, now: at(14, 0), calendar: seoul) == nil)
    }

    @Test func koreanKeyboardTypos() {
        // 한글 자판 상태로 "1h30m", "25m", "90s"를 친 경우
        #expect(duration("1ㅗ30ㅡ") == 5400)
        #expect(duration("25ㅡ") == 1500)
        #expect(duration("90ㄴ") == 90)
        #expect(duration("5ㄴㄷㅊ") == 5)          // "5sec"
        // 조합된 음절도 자모 단위로 푼다
        #expect(KoreanKeyboard.toQwerty("각ㅘ") == "rkrhk")
    }

    @Test func canonicalRoundTrips() {
        for input in ["25", "1h30", "90s", "1:05:07"] {
            let parsed = InputParser.parse(input, now: at(14, 0), calendar: seoul)!
            let again = InputParser.parse(parsed.canonical!, now: at(14, 0), calendar: seoul)!
            #expect(again.command == parsed.command)
        }
        #expect(InputParser.parse("1h30", calendar: seoul)?.canonical == "1h 30m")
    }
}

@Suite struct ClockParsing {
    private func until(_ s: String, now: Date = at(14, 0)) -> (Int, Int, Int)? {
        guard case .until(let d)? = InputParser.parse(s, now: now, calendar: seoul)?.command else { return nil }
        return hm(d)
    }

    @Test func twentyFourHour() {
        #expect(until("15:30")! == (18, 15, 30))
        #expect(until("0:15")! == (19, 0, 15))
        #expect(until("23:59")! == (18, 23, 59))
    }

    @Test func passedTimeRollsToTomorrow() {
        #expect(until("13:00")! == (19, 13, 0))
    }

    @Test func ambiguousHourPicksNearestFuture() {
        // 오후 2시에 "3:30" → 15:30, "1:00" → 다음 날 01:00이 아니라 오늘 13:00은 지났으므로 01:00(다음 날)
        #expect(until("3:30")! == (18, 15, 30))
        #expect(until("1:00")! == (19, 1, 0))
        // 오전 9시에 "10:00" → 오늘 10:00
        #expect(until("10:00", now: at(9, 0))! == (18, 10, 0))
    }

    @Test func meridiem() {
        #expect(until("3pm")! == (18, 15, 0))
        #expect(until("3:30 pm")! == (18, 15, 30))
        #expect(until("9am")! == (19, 9, 0))
        #expect(until("12am")! == (19, 0, 0))
        #expect(until("12pm")! == (19, 12, 0))
        #expect(until("3ㅔㅡ")! == (18, 15, 0))   // 한글 자판으로 친 "3pm"
    }

    @Test func korean() {
        #expect(until("오후 3시")! == (18, 15, 0))
        #expect(until("오후 3시 30분")! == (18, 15, 30))
        #expect(until("오후3시반")! == (18, 15, 30))
        #expect(until("15시")! == (18, 15, 0))
        #expect(until("오전 9시")! == (19, 9, 0))
        #expect(until("3시")! == (18, 15, 0))
    }

    @Test(arguments: ["24:00", "12:60", "13pm", "0am", "25시"])
    func rejects(_ input: String) {
        #expect(until(input) == nil)
    }

    @Test func canonicalIs24Hour() {
        #expect(InputParser.parse("3pm", now: at(14, 0), calendar: seoul)?.canonical == "15:00")
    }
}

@Suite struct OtherCommands {
    @Test func adjust() {
        #expect(InputParser.parse("+5")?.command == .adjust(300))
        #expect(InputParser.parse("-1m")?.command == .adjust(-60))
        #expect(InputParser.parse("+ 1h")?.command == .adjust(3600))
        #expect(InputParser.parse("+5")?.canonical == nil)
    }

    @Test func cycle() {
        #expect(InputParser.parse("25/5")?.command == .cycle(focus: 1500, rest: 300))
        #expect(InputParser.parse("50m / 10m")?.command == .cycle(focus: 3000, rest: 600))
        #expect(InputParser.parse("25/5")?.canonical == "25m/5m")
        #expect(InputParser.parse("pomo")?.command == .cycle(focus: 1500, rest: 300))
        #expect(InputParser.parse("뽀모도로", defaultCycle: RepeatCycle(focus: 3000, rest: 600))?.command
                == .cycle(focus: 3000, rest: 600))
        #expect(InputParser.parse("25/") == nil)
        #expect(InputParser.parse("25/5/5") == nil)
    }
}

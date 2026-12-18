import Foundation
import Testing
@testable import TimerCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func started(_ input: String, now: Date = t0) -> TimerMachine {
    var m = TimerMachine()
    do { let ok = m.apply(InputParser.parse(input, now: now)!, now: now); #expect(ok) }
    return m
}

@Suite struct TimerMachineTests {
    @Test func countsDownAndFinishes() {
        var m = started("25")
        #expect(m.session!.remaining(at: t0 + 60) == 1440)
        do { let ok = m.tick(now: t0 + 1499).isEmpty; #expect(ok) }
        do { let ok = m.tick(now: t0 + 1500) == [.finished]; #expect(ok) }
        #expect(m.session!.isFinished)
        #expect(m.session!.overtime(at: t0 + 1542) == 42)
        do { let ok = m.tick(now: t0 + 1600).isEmpty; #expect(ok) }   // 끝난 뒤에는 다시 알리지 않는다
    }

    /// B1: 일시정지 중에는 남은 시간이 줄지 않아야 하고, 저장했다 불러와도 그대로여야 한다.
    @Test func pausedTimeDoesNotDrain() throws {
        var m = started("10")
        do { let ok = m.pause(now: t0 + 100); #expect(ok) }
        #expect(m.session!.remaining(at: t0 + 100) == 500)
        #expect(m.session!.remaining(at: t0 + 10_000) == 500)

        let restored = try JSONDecoder().decode(TimerMachine.self, from: JSONEncoder().encode(m))
        #expect(restored.session!.remaining(at: t0 + 99_999) == 500)

        do { let ok = m.resume(now: t0 + 1000); #expect(ok) }
        #expect(m.session!.remaining(at: t0 + 1000) == 500)
        do { let ok = m.tick(now: t0 + 1500) == [.finished]; #expect(ok) }
    }

    /// B2: 끝난 타이머는 일시정지/재개가 되지 않아야 한다.
    @Test func finishedTimerCannotBePaused() {
        var m = started("1")
        _ = m.tick(now: t0 + 60)
        do { let ok = !m.pause(now: t0 + 61); #expect(ok) }
        do { let ok = !m.togglePause(now: t0 + 62); #expect(ok) }
        #expect(m.session!.isFinished)
        do { let ok = m.tick(now: t0 + 63).isEmpty; #expect(ok) }
    }

    @Test func adjustWhileRunningAndPaused() {
        var m = started("10")
        do { let ok = m.adjust(by: 300, now: t0); #expect(ok) }
        #expect(m.session!.remaining(at: t0) == 900)
        #expect(m.session!.total == 900)
        // 남은 시간보다 많이 빼도 1초는 남는다
        do { let ok = m.adjust(by: -10_000, now: t0 + 10); #expect(ok) }
        #expect(m.session!.remaining(at: t0 + 10) == 1)
        #expect(!m.session!.isFinished)

        var p = started("10")
        p.pause(now: t0)
        p.adjust(by: -120, now: t0)
        #expect(p.session!.remaining(at: t0 + 999) == 480)
    }

    @Test func plusOnNothingStartsTimer_plusOnFinishedSnoozes() {
        var m = TimerMachine()
        do { let ok = !m.adjust(by: -60, now: t0); #expect(ok) }
        do { let ok = m.apply(InputParser.parse("+5")!, now: t0); #expect(ok) }
        #expect(m.session!.remaining(at: t0) == 300)

        _ = m.tick(now: t0 + 300)
        #expect(m.session!.isFinished)
        do { let ok = !m.adjust(by: -60, now: t0 + 310); #expect(ok) }
        do { let ok = m.adjust(by: 60, now: t0 + 310); #expect(ok) }
        #expect(m.session!.isRunning)
        #expect(m.session!.remaining(at: t0 + 310) == 60)
    }

    @Test func untilPastTimeIsRejected() {
        var m = TimerMachine()
        let parsed = ParsedInput(command: .until(t0 - 10), canonical: "x")
        do { let ok = !m.apply(parsed, now: t0); #expect(ok) }
        #expect(m.session == nil)
    }

    @Test func cycleAlternatesWithoutDrift() {
        var m = started("25/5")
        do { let ok = m.tick(now: t0 + 1500.3) == [.phaseStarted(.rest)]; #expect(ok) }
        #expect(m.session!.phase == .rest)
        #expect(m.session!.completedFocusCount == 1)
        // 다음 구간은 구간 끝(1500)부터 5분이지, tick이 늦게 온 시각(1500.3)부터가 아니다.
        #expect(m.session!.remaining(at: t0 + 1800) == 0)
        do { let ok = m.tick(now: t0 + 1800) == [.phaseStarted(.focus)]; #expect(ok) }
        #expect(m.session!.total == 1500)
    }

    @Test func cycleCatchesUpAfterLongGap() {
        var m = started("25/5")
        // 1시간 40분 뒤: 25+5+25+5+25 = 85분 지점에서 휴식 시작, 90분에 집중 시작
        let events = m.tick(now: t0 + 100 * 60)
        #expect(events == [.phaseStarted(.focus)])
        #expect(m.session!.phase == .focus)
        #expect(m.session!.remaining(at: t0 + 100 * 60) == 15 * 60)
    }

    @Test func upcomingBoundaries() {
        let single = started("10")
        #expect(single.upcomingBoundaries() == [TimerBoundary(date: t0 + 600, nextPhase: nil, nextLength: 0)])

        let cycle = started("25/5")
        let b = cycle.upcomingBoundaries(limit: 3)
        #expect(b.map(\.date) == [t0 + 1500, t0 + 1800, t0 + 3300])
        #expect(b.map(\.nextPhase) == [.rest, .focus, .rest])

        var paused = started("10")
        paused.pause(now: t0)
        #expect(paused.upcomingBoundaries().isEmpty)
    }

    /// B3: 숫자가 바뀌는 순간에 맞춰 갱신해야 한다.
    @Test func nextDisplayChangeAlignsToSecondBoundaries() {
        let m = started("25")
        #expect(m.nextDisplayChange(after: t0) == t0 + 1)
        #expect(m.nextDisplayChange(after: t0 + 0.4) == t0 + 1)
        #expect(m.nextDisplayChange(after: t0 + 1) == t0 + 2)

        var f = started("1")
        _ = f.tick(now: t0 + 60)
        #expect(f.nextDisplayChange(after: t0 + 60.2) == t0 + 61)
    }
}

@Suite struct FormatterTests {
    /// B3: 시작 직후에 1초가 빠져 보이면 안 된다.
    @Test func roundsUp() {
        #expect(TimeFormatter.countdown(1500, style: .standard) == "25:00")
        #expect(TimeFormatter.countdown(1499.98, style: .standard) == "25:00")
        #expect(TimeFormatter.countdown(1499.0, style: .standard) == "24:59")
        #expect(TimeFormatter.countdown(0.2, style: .standard) == "0:01")
        #expect(TimeFormatter.countdown(0, style: .standard) == "0:00")
    }

    /// B4: 1시간 넘는 시간과 1시간 미만이 같은 모양으로 보이면 안 된다.
    @Test func hoursAreUnambiguous() {
        #expect(TimeFormatter.countdown(3900, style: .standard) == "1:05:00")
        #expect(TimeFormatter.countdown(65, style: .standard) == "1:05")
        #expect(TimeFormatter.countdown(36_000, style: .standard) == "10:00:00")
    }

    @Test func otherStyles() {
        #expect(TimeFormatter.countdown(1453, style: .minutes) == "25′")
        #expect(TimeFormatter.countdown(1440, style: .minutes) == "24′")
        #expect(TimeFormatter.countdown(1453, style: .seconds) == "1453")
        #expect(TimeFormatter.overtime(42.7, style: .standard) == "+0:42")
        #expect(TimeFormatter.overtime(125, style: .minutes) == "+2′")
        #expect(TimeFormatter.overtime(125, style: .seconds) == "+125")
    }
}

@Suite struct RecentsTests {
    @Test func recordsUniqueMostRecentFirst() {
        var r = RecentsList(recentLimit: 3)
        for s in ["25m", "5m", "25m", "1h", "15:00"] { r.record(s) }
        #expect(r.recents == ["15:00", "1h", "25m"])
        r.record("")
        #expect(r.recents.count == 3)
    }

    @Test func favoritesComeFirstWithoutDuplicates() {
        var r = RecentsList()
        r.record("25m"); r.record("5m")
        r.toggleFavorite("25m"); r.toggleFavorite("25m/5m")
        #expect(r.suggestions == ["25m", "25m/5m", "5m"])
        r.toggleFavorite("25m")
        #expect(!r.isFavorite("25m"))
    }
}

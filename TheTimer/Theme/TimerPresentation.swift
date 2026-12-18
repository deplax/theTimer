import SwiftUI
import TimerCore

/// 메뉴바·팝오버·플로팅 창이 같은 규칙으로 타이머 하나를 보여 주도록 표시 상태를 한곳에서 계산한다.
struct TimerPresentation: Equatable {
    enum Tone: Equatable {
        /// 기본
        case normal
        /// 일시정지: 흐리게
        case dimmed
        /// 마지막 1분, 초과 시간: 강조색
        case accent
        /// 반복·루틴의 휴식 단계
        case rest
        /// 타이머 없음
        case idle
        /// 남은 시간 색 옵션. 0 = 막 시작, 1 = 끝. 세이지 → 모래 → 코랄로 서서히 섞인다.
        case timeLeft(Double)
    }

    var text: String
    var tone: Tone
    /// 이 타이머만의 강조색(프리셋)
    var tint: AccentChoice?
    /// 끝나고 아직 확인하지 않음: 깜빡인다
    var blinking: Bool
    /// 콜론 깜빡임 옵션이 켜져 있고 홀수 초일 때 콜론을 흐리게
    var colonDimmed: Bool
    var progress: Double
    var hasSession: Bool
    var isPaused: Bool
    var isFinished: Bool
    var isStopwatch: Bool
    var name: String?
    /// 루틴·반복의 단계 표시: `운동 · 2/3`, `휴식 · 3회`
    var stepLabel: String?
    var lapCount: Int
    /// 숫자가 1초보다 자주 바뀌어서 애니메이션하면 안 된다(밀리초).
    var isFast: Bool
    var accessibilityLabel: String
    /// 마지막 1분(또는 끝남). 남은 시간 색 옵션에서 숫자에도 옅게 색을 입힌다.
    var lastMinute = false

    static let lastMinuteThreshold: TimeInterval = 60

    var remainingFraction: Double { hasSession && !isStopwatch ? max(0, min(1, 1 - progress)) : 1 }

    @MainActor
    init(item: TimerItem?, controller: TimerController, settings: AppSettings, now: Date? = nil, menuBar: Bool = false) {
        self.init(item: item, now: now ?? controller.now, alarming: item.map { controller.alarming.contains($0.id) } ?? false,
                  format: menuBar ? settings.timeFormat.withoutFraction : settings.timeFormat,
                  blinkColon: settings.blinkColon, showOvertime: settings.showOvertime,
                  colorByTimeLeft: settings.colorByTimeLeft)
    }

    init(item: TimerItem?, now: Date, alarming: Bool, format: TimeFormat, blinkColon: Bool, showOvertime: Bool,
         colorByTimeLeft: Bool) {
        let session = item?.session
        hasSession = session != nil
        isPaused = session?.isPaused ?? false
        isFinished = session?.isFinished ?? false
        isStopwatch = session?.isStopwatch ?? false
        progress = session?.progress(at: now) ?? 0
        blinking = alarming
        tint = item?.tint.flatMap(AccentChoice.init(rawValue:))
        name = session?.name
        lapCount = session?.laps.count ?? 0
        isFast = format.effectiveFractionDigits > 0 && session?.isRunning == true
        stepLabel = session.flatMap(Self.stepLabel)

        guard let session else {
            text = TimeFormatter.countdown(0, format: format)
            tone = .idle
            colonDimmed = false
            accessibilityLabel = String(localized: "No timer")
            return
        }

        let prefix = session.name.map { $0 + ", " } ?? ""
        if session.isStopwatch {
            let elapsed = session.elapsed(at: now)
            text = TimeFormatter.elapsed(elapsed, format: format)
            tone = session.isPaused ? .dimmed : .normal
            accessibilityLabel = prefix + String(localized: "Stopwatch, \(Self.spoken(Int(elapsed)))")
            colonDimmed = blinkColon && session.isRunning && Int(elapsed) % 2 == 1
            return
        }

        let remaining = session.remaining(at: now)
        if session.isFinished {
            if showOvertime {
                let over = session.overtime(at: now)
                text = TimeFormatter.overtime(over, format: format)
                accessibilityLabel = prefix + String(localized: "Over by \(Self.spoken(Int(over)))")
            } else {
                text = TimeFormatter.countdown(0, format: format)
                accessibilityLabel = prefix + String(localized: "Time's up")
            }
            tone = colorByTimeLeft ? .timeLeft(1) : .accent
            lastMinute = true
        } else {
            text = TimeFormatter.countdown(remaining, format: format)
            let shown = TimeFormatter.shownSeconds(remaining: remaining)
            accessibilityLabel = prefix + (session.isPaused
                ? String(localized: "Paused, \(Self.spoken(shown)) left")
                : String(localized: "\(Self.spoken(shown)) left"))
            let fraction = session.total > 0 ? remaining / session.total : 1
            lastMinute = remaining <= Self.lastMinuteThreshold && !session.isPaused
            if session.isPaused {
                tone = .dimmed
            } else if session.phase == .rest {
                tone = .rest
            } else if colorByTimeLeft {
                // 지난 만큼 서서히 섞는다. 마지막 1분은 거의 코랄.
                var t = 1 - max(0, min(1, fraction))
                if remaining <= Self.lastMinuteThreshold { t = max(t, 0.9) }
                tone = .timeLeft((t * 50).rounded() / 50)   // 2% 단위: 매초 다시 그리지 않게
            } else if remaining <= Self.lastMinuteThreshold {
                tone = .accent
            } else {
                tone = .normal
            }
        }
        colonDimmed = blinkColon && session.isRunning && format.largest > .seconds && format.smallest == .seconds
            && TimeFormatter.shownSeconds(remaining: remaining) % 2 == 1
    }

    static func stepLabel(_ session: TimerSession) -> String? {
        guard let plan = session.plan, let step = session.currentStep else { return nil }
        let stepName = step.name ?? (step.isRest ? String(localized: "Break") : String(localized: "Focus"))
        if let rounds = plan.rounds {
            if plan.steps.count > 1 && rounds == 1 {
                return "\(stepName) · \(session.stepIndex + 1)/\(plan.steps.count)"
            }
            return "\(stepName) · \(min(session.round + 1, rounds))/\(rounds)"
        }
        return "\(stepName) · \(session.round + 1)"
    }

    static func spoken(_ seconds: Int) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .full
        f.allowedUnits = seconds >= 86400 ? [.day, .hour, .minute] : seconds >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
        return f.string(from: TimeInterval(seconds)) ?? "\(seconds)"
    }
}

extension TimerPresentation {
    /// 숫자 색.
    /// - 남은 시간 색 옵션: 그림이 있으면 숫자는 무채색, 마지막 1분만 코랄을 옅게.
    ///   숫자만 있는 모양이면 그림 대신 숫자에 같은 색을 반쯤만 입힌다.
    func digitColor(_ settings: AppSettings, hasGraphic: Bool) -> Color {
        // 프리셋 색: 그림이 있으면 그림만, 숫자만 있으면 숫자에 옅게.
        if tone == .normal, let tint {
            return hasGraphic ? .primary : Color(nsColor: Palette.toward(tint.nsColor, amount: 0.65))
        }
        guard case .timeLeft(let t) = tone else { return tone.color(settings, tint: tint) }
        if hasGraphic {
            return lastMinute ? Color(nsColor: Palette.toward(Palette.coral, amount: 0.75)) : .primary
        }
        return Color(nsColor: Palette.toward(Palette.timeLeft(t), amount: lastMinute ? 0.8 : 0.5))
    }
}

/// 채도를 낮춘 색. 신호등 원색 대신 쓴다.
enum Palette {
    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    static let sage = rgb(0.56, 0.76, 0.60)
    static let sand = rgb(0.88, 0.76, 0.52)
    static let coral = rgb(0.93, 0.52, 0.46)
    static let teal = rgb(0.45, 0.74, 0.76)

    /// 0 = 막 시작(세이지), 0.5 = 모래, 1 = 코랄
    static func timeLeft(_ t: Double) -> NSColor {
        let t = max(0, min(1, t))
        return t < 0.5 ? mix(sage, sand, t / 0.5) : mix(sand, coral, (t - 0.5) / 0.5)
    }

    static func mix(_ a: NSColor, _ b: NSColor, _ amount: Double) -> NSColor {
        a.blended(withFraction: CGFloat(amount), of: b) ?? b
    }

    /// 기본 글자색에서 color 쪽으로 amount만큼. 밝은·어두운 화면 모두에서 맞게 그때그때 계산한다.
    static func toward(_ color: NSColor, amount: Double) -> NSColor {
        NSColor(name: nil) { appearance in
            var base = NSColor.labelColor
            appearance.performAsCurrentDrawingAppearance {
                base = NSColor.labelColor.usingColorSpace(.sRGB) ?? .white
            }
            return mix(base, color, amount)
        }
    }
}

extension TimerPresentation.Tone {
    /// 숫자와 그림이 같은 규칙으로 색을 쓴다. 강조색은 마지막 1분·초과 시간에만.
    func color(_ settings: AppSettings, tint: AccentChoice? = nil) -> Color {
        Color(nsColor: nsColor(settings, tint: tint) ?? .labelColor).opacity(self == .idle ? 0.28 : self == .dimmed ? 0.5 : 1)
    }

    /// nil이면 기본 글자색(메뉴바는 시스템이 맞춘다).
    func nsColor(_ settings: AppSettings, tint: AccentChoice? = nil) -> NSColor? {
        switch self {
        case .normal, .dimmed: tint?.nsColor
        case .idle: nil
        case .accent: (tint ?? settings.accent).nsColor
        case .rest: Palette.teal
        case .timeLeft(let t): Palette.timeLeft(t)
        }
    }
}

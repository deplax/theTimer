import SwiftUI
import TimerCore

/// 메뉴바와 플로팅 창이 같은 규칙으로 숫자를 보여 주도록 표시 상태를 한곳에서 계산한다.
struct TimerPresentation: Equatable {
    enum Tone: Equatable {
        /// 기본
        case normal
        /// 일시정지: 흐리게
        case dimmed
        /// 마지막 1분, 초과 시간: 강조색
        case accent
        /// 반복 모드의 휴식 구간
        case rest
        /// 타이머 없음
        case idle
    }

    var text: String
    var tone: Tone
    /// 끝나고 아직 확인하지 않음: 깜빡인다
    var blinking: Bool
    /// 콜론 깜빡임 옵션이 켜져 있고 홀수 초일 때 콜론을 흐리게
    var colonDimmed: Bool
    var progress: Double
    var hasSession: Bool
    var isPaused: Bool
    var isFinished: Bool
    var accessibilityLabel: String

    static let lastMinuteThreshold: TimeInterval = 60

    @MainActor
    init(controller: TimerController, settings: AppSettings) {
        self.init(session: controller.session, now: controller.now, alarming: controller.isAlarming,
                  style: settings.displayStyle, blinkColon: settings.blinkColon, showOvertime: settings.showOvertime)
    }

    init(session: TimerSession?, now: Date, alarming: Bool, style: DisplayStyle, blinkColon: Bool, showOvertime: Bool) {
        hasSession = session != nil
        isPaused = session?.isPaused ?? false
        isFinished = session?.isFinished ?? false
        progress = session?.progress(at: now) ?? 0
        blinking = alarming

        guard let session else {
            text = TimeFormatter.countdown(0, style: style)
            tone = .idle
            colonDimmed = false
            accessibilityLabel = String(localized: "No timer")
            return
        }

        let remaining = session.remaining(at: now)
        if session.isFinished {
            if showOvertime {
                let over = session.overtime(at: now)
                text = TimeFormatter.overtime(over, style: style)
                accessibilityLabel = String(localized: "Over by \(Self.spoken(Int(over)))")
            } else {
                text = TimeFormatter.countdown(0, style: style)
                accessibilityLabel = String(localized: "Time's up")
            }
            tone = .accent
        } else {
            text = TimeFormatter.countdown(remaining, style: style)
            let shown = TimeFormatter.shownSeconds(remaining: remaining)
            accessibilityLabel = session.isPaused
                ? String(localized: "Paused, \(Self.spoken(shown)) left")
                : String(localized: "\(Self.spoken(shown)) left")
            if session.isPaused {
                tone = .dimmed
            } else if session.phase == .rest {
                tone = .rest
            } else if remaining <= Self.lastMinuteThreshold {
                tone = .accent
            } else {
                tone = .normal
            }
        }
        colonDimmed = blinkColon && session.isRunning && style == .standard
            && TimeFormatter.shownSeconds(remaining: remaining) % 2 == 1
    }

    static func spoken(_ seconds: Int) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .full
        f.allowedUnits = seconds >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
        return f.string(from: TimeInterval(seconds)) ?? "\(seconds)"
    }
}

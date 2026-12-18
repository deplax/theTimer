import AppIntents
import TimerCore

/// 단축어·Spotlight·Siri에서 쓰는 동작들. 앱 안에서 실행되고, 앱을 앞으로 띄우지 않는다.

struct StartTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Timer"
    static let description = IntentDescription("Starts a timer. Accepts the same input as the app: 25, 1h 30m, 15:30, 3pm, 25/5.")

    @Parameter(title: "Duration or Time", requestValueDialog: "How long? (25, 1h 30m, 15:30…)")
    var input: String

    static var parameterSummary: some ParameterSummary {
        Summary("Start a timer for \(\.$input)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard TimerController.shared.submit(input) else {
            throw $input.needsValueError("I couldn't read that. Try 25, 1h 30m or 15:30.")
        }
        let p = TimerPresentation(controller: .shared, settings: .shared)
        return .result(dialog: "Timer started: \(p.text)")
    }
}

struct PauseResumeTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause or Resume Timer"

    @MainActor
    func perform() async throws -> some IntentResult {
        TimerController.shared.togglePause()
        return .result()
    }
}

struct StopTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Timer"

    @MainActor
    func perform() async throws -> some IntentResult {
        TimerController.shared.stop()
        return .result()
    }
}

struct AddTimeIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Time to Timer"

    @Parameter(title: "Minutes", default: 5, inclusiveRange: (-600, 600))
    var minutes: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$minutes) minutes")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        TimerController.shared.adjust(by: TimeInterval(minutes * 60))
        return .result()
    }
}

struct TimeLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Time Left"

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let p = TimerPresentation(controller: .shared, settings: .shared)
        return .result(value: p.text, dialog: "\(p.accessibilityLabel)")
    }
}

struct TheTimerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTimerIntent(),
                    phrases: ["Start a timer in \(.applicationName)", "Start \(.applicationName)"],
                    shortTitle: "Start Timer", systemImageName: "timer")
        AppShortcut(intent: PauseResumeTimerIntent(),
                    phrases: ["Pause \(.applicationName)", "Resume \(.applicationName)"],
                    shortTitle: "Pause or Resume", systemImageName: "playpause")
        AppShortcut(intent: StopTimerIntent(),
                    phrases: ["Stop \(.applicationName)"],
                    shortTitle: "Stop Timer", systemImageName: "stop")
        AppShortcut(intent: TimeLeftIntent(),
                    phrases: ["How much time is left in \(.applicationName)"],
                    shortTitle: "Time Left", systemImageName: "hourglass")
    }
}

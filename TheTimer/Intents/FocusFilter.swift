import AppIntents

/// 시스템 설정 › 집중 모드 › 집중 모드 필터에서 고른다. 집중 모드가 켜져 있는 동안 소리를 끄거나 플로팅 창을 숨긴다.
struct TheTimerFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Set The Timer Behavior"
    static let description: IntentDescription? = IntentDescription("Mute sounds or hide the floating timer during this Focus.")

    @Parameter(title: "Mute Sounds", default: true)
    var muteSounds: Bool

    @Parameter(title: "Hide Floating Timer", default: false)
    var hideFloating: Bool

    var displayRepresentation: DisplayRepresentation {
        var parts: [String] = []
        if muteSounds { parts.append(String(localized: "Mute Sounds")) }
        if hideFloating { parts.append(String(localized: "Hide Floating Timer")) }
        return DisplayRepresentation(title: "The Timer",
                                     subtitle: LocalizedStringResource(stringLiteral: parts.joined(separator: ", ")))
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppSettings.shared.focusFilterMute = muteSounds
        AppSettings.shared.focusFilterHideFloating = hideFloating
        return .result()
    }
}

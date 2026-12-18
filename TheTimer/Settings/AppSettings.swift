import AppKit
import Observation
import SwiftUI
import TimerCore

enum ThemeKind: String, CaseIterable, Identifiable {
    case glassClear, glassRegular, digitsOnly, solidDark, solidLight, system
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .glassClear: "Clear Glass"
        case .glassRegular: "Frosted Glass"
        case .digitsOnly: "Numbers Only"
        case .solidDark: "Dark"
        case .solidLight: "Light"
        case .system: "Match System"
        }
    }

    var isGlass: Bool { self == .glassClear || self == .glassRegular }

    /// 테마마다 보기 좋은 배경 진하기(0~1). 유리는 위에 덧칠하는 양, 나머지는 바탕 자체의 진하기.
    var defaultBackground: Double {
        switch self {
        case .glassClear: 0.2
        case .glassRegular: 0.1
        case .digitsOnly: 0
        case .solidDark, .solidLight, .system: 1
        }
    }

    /// 테마마다 보기 좋은 글자 크기(배율).
    var defaultTextScale: Double {
        switch self {
        case .glassClear, .glassRegular: 1
        case .digitsOnly: 1.08
        case .solidDark, .solidLight, .system: 0.94
        }
    }

    /// 메뉴바 입력 패널처럼 바탕이 꼭 있어야 하는 곳에서 쓸 테마. "숫자만"은 바탕이 없으므로 유리로 바꾼다.
    var withBackground: ThemeKind { self == .digitsOnly ? .glassRegular : self }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case system, orange, red, pink, purple, blue, teal, green, yellow
    var id: String { rawValue }

    /// 원색 대신 채도를 낮춘 색. 숫자 하나만 있는 화면에서 튀지 않게 한다.
    var nsColor: NSColor {
        switch self {
        case .system: .controlAccentColor
        case .orange: Palette.rgb(0.91, 0.62, 0.42)
        case .red: Palette.coral
        case .pink: Palette.rgb(0.90, 0.58, 0.68)
        case .purple: Palette.rgb(0.66, 0.58, 0.86)
        case .blue: Palette.rgb(0.47, 0.64, 0.90)
        case .teal: Palette.teal
        case .green: Palette.sage
        case .yellow: Palette.sand
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    var title: LocalizedStringResource {
        switch self {
        case .system: "System Accent"
        case .orange: "Orange"
        case .red: "Red"
        case .pink: "Pink"
        case .purple: "Purple"
        case .blue: "Blue"
        case .teal: "Teal"
        case .green: "Green"
        case .yellow: "Yellow"
        }
    }
}

enum DigitFont: String, CaseIterable, Identifiable {
    case standard, rounded, monospaced
    var id: String { rawValue }
    var design: Font.Design {
        switch self {
        case .standard: .default
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
    }
    var title: LocalizedStringResource {
        switch self {
        case .standard: "SF Pro"
        case .rounded: "SF Pro Rounded"
        case .monospaced: "SF Mono"
        }
    }
}

enum DigitWeight: String, CaseIterable, Identifiable {
    case ultraLight, thin, light, regular, medium
    var id: String { rawValue }
    var weight: Font.Weight {
        switch self {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        }
    }
    var title: LocalizedStringResource {
        switch self {
        case .ultraLight: "Ultralight"
        case .thin: "Thin"
        case .light: "Light"
        case .regular: "Regular"
        case .medium: "Medium"
        }
    }
}

enum MenuBarMode: String, CaseIterable, Identifiable {
    case digits, ring, pie
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .digits: "Numbers"
        case .ring: "Progress Ring"
        case .pie: "Pie"
        }
    }
}

/// 플로팅 창에서 남은 시간을 보여 주는 모양.
enum VisualStyle: String, CaseIterable, Identifiable {
    case digits, flip, ringDigits, ticks, ring, pie, bar, dots, water, orb, hourglass, tomato
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .digits: "Numbers"
        case .flip: "Flip Clock"
        case .ring: "Ring"
        case .ringDigits: "Ring with Numbers Inside"
        case .ticks: "Tick Ring"
        case .pie: "Pie"
        case .bar: "Bar"
        case .dots: "Dots"
        case .water: "Water"
        case .orb: "Glow Orb"
        case .hourglass: "Hourglass"
        case .tomato: "Tomato"
        }
    }
    var symbol: String {
        switch self {
        case .digits: "textformat.123"
        case .flip: "rectangle.split.2x1"
        case .ring: "circle.dashed"
        case .ringDigits: "clock"
        case .ticks: "circle.dotted.circle"
        case .pie: "chart.pie"
        case .bar: "minus"
        case .dots: "circle.grid.3x3"
        case .water: "drop"
        case .orb: "circle.circle"
        case .hourglass: "hourglass"
        case .tomato: "leaf"
        }
    }
    /// 작은 숫자 옵션이 뜻이 있는 모양(숫자가 이미 모양 안에 있으면 아님)
    var canShowSmallDigits: Bool { ![.digits, .flip, .ringDigits, .ticks].contains(self) }
}

/// 알림음. 앱에 들어 있는 전용 소리라 OS 알림과 앱이 같은 소리를 낸다. (Tools/make_sounds.py)
/// `custom`은 사용자가 고른 파일(앱 컨테이너에 복사해 둔다).
enum AlarmSound: String, CaseIterable, Identifiable {
    case none, chime, bell, soft, pulse, custom
    var id: String { rawValue }
    /// 앱 번들 안의 파일 이름(확장자 제외)
    var fileName: String? {
        switch self {
        case .none, .custom: nil
        default: rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }
    var title: LocalizedStringResource {
        switch self {
        case .none: "Silent"
        case .chime: "Chime"
        case .bell: "Bell"
        case .soft: "Soft"
        case .pulse: "Pulse"
        case .custom: "Custom File…"
        }
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, ko, ja, zhHans = "zh-Hans", zhHant = "zh-Hant", es, fr, de, ptBR = "pt-BR", it
    var id: String { rawValue }
    /// 각 언어 이름은 그 언어로 쓴다.
    var title: String {
        switch self {
        case .system: String(localized: "System Language")
        case .en: "English"
        case .ko: "한국어"
        case .ja: "日本語"
        case .zhHans: "简体中文"
        case .zhHant: "繁體中文"
        case .es: "Español"
        case .fr: "Français"
        case .de: "Deutsch"
        case .ptBR: "Português (Brasil)"
        case .it: "Italiano"
        }
    }
}

/// 새 타이머가 플로팅 창에 열리는 방식.
enum NewTimerPlacement: String, CaseIterable, Identifiable {
    /// 지금 창에 카드처럼 쌓는다(좌우로 넘김).
    case stack
    /// 타이머마다 새 창.
    case window
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .stack: "Stack in One Window"
        case .window: "Separate Windows"
        }
    }
}

/// 자주 쓰는 타이머. 입력창과 같은 문법의 글 + 소리·색.
struct Preset: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var input: String
    var sound: String?
    var tint: String?
}

extension TimeFormat {
    /// 메뉴·설정에서 바로 고르는 조합.
    struct Preset: Identifiable {
        let id: String
        let title: LocalizedStringResource
        let format: TimeFormat
    }

    static let presets: [Preset] = [
        Preset(id: "auto", title: "Hours, minutes, seconds", format: TimeFormat()),
        Preset(id: "hm", title: "Hours and minutes", format: TimeFormat(largest: .days, smallest: .minutes)),
        Preset(id: "ms", title: "Minutes and seconds", format: TimeFormat(largest: .minutes, smallest: .seconds)),
        Preset(id: "h", title: "Hours only", format: TimeFormat(largest: .hours, smallest: .hours)),
        Preset(id: "m", title: "Minutes only", format: TimeFormat(largest: .minutes, smallest: .minutes)),
        Preset(id: "s", title: "Seconds only", format: TimeFormat(largest: .seconds, smallest: .seconds)),
        Preset(id: "sss", title: "With milliseconds", format: TimeFormat(fractionDigits: 3)),
    ]

    /// 앞자리 0·단위 글자 같은 꾸밈을 빼고 같은 조합인지.
    func sameUnits(as other: TimeFormat) -> Bool {
        largest == other.largest && smallest == other.smallest
            && effectiveFractionDigits == other.effectiveFractionDigits
    }

    /// 메뉴바용: 밀리초는 메뉴바 폭을 계속 흔들고 전력을 써서 뺀다.
    var withoutFraction: TimeFormat {
        var f = self
        f.fractionDigits = 0
        return f
    }
}

extension TimeFormat.Unit {
    var title: LocalizedStringResource {
        switch self {
        case .days: "Days"
        case .hours: "Hours"
        case .minutes: "Minutes"
        case .seconds: "Seconds"
        }
    }
}

/// 사용자 설정. 바뀌는 즉시 UserDefaults에 저장한다. (이전 앱의 B10: 재시작하면 설정이 사라지던 문제)
@Observable
final class AppSettings {
    static let shared = AppSettings()

    @ObservationIgnored private let defaults: UserDefaults

    var theme: ThemeKind { didSet { save(theme.rawValue, "theme") } }
    var accent: AccentChoice { didSet { save(accent.rawValue, "accent") } }
    var digitFont: DigitFont { didSet { save(digitFont.rawValue, "digitFont") } }
    var digitWeight: DigitWeight { didSet { save(digitWeight.rawValue, "digitWeight") } }
    var timeFormat: TimeFormat { didSet { saveJSON(timeFormat, "timeFormat") } }
    var blinkColon: Bool { didSet { save(blinkColon, "blinkColon") } }
    var menuBarMode: MenuBarMode { didSet { save(menuBarMode.rawValue, "menuBarMode") } }
    /// 타이머가 여러 개일 때 메뉴바에 개수를 덧붙인다. `9:30 ·3`
    var menuBarShowsCount: Bool { didSet { save(menuBarShowsCount, "menuBarShowsCount") } }
    var visualStyle: VisualStyle { didSet { save(visualStyle.rawValue, "visualStyle") } }
    /// 숫자가 아닌 모양일 때 작은 숫자도 함께 보인다.
    var showDigitsWithVisual: Bool { didSet { save(showDigitsWithVisual, "showDigitsWithVisual") } }
    /// 남은 비율에 따라 초록 → 노랑 → 빨강.
    var colorByTimeLeft: Bool { didSet { save(colorByTimeLeft, "colorByTimeLeft") } }

    var showOvertime: Bool { didSet { save(showOvertime, "showOvertime") } }
    /// 모든 소리를 끈다(알림 배너는 그대로).
    var muted: Bool { didSet { save(muted, "muted") } }
    var sound: AlarmSound { didSet { save(sound.rawValue, "sound") } }
    /// 반복·루틴의 단계가 바뀔 때
    var stepSound: AlarmSound { didSet { save(stepSound.rawValue, "stepSound") } }
    /// 미리 알림("5분 남음")
    var preAlertSound: AlarmSound { didSet { save(preAlertSound.rawValue, "preAlertSound") } }
    var customSoundName: String? { didSet { save(customSoundName ?? "", "customSoundName") } }
    var volume: Double { didSet { save(volume, "volume") } }
    var repeatAlarm: Bool { didSet { save(repeatAlarm, "repeatAlarm") } }
    /// 반복 알람을 작게 시작해서 점점 크게
    var escalatingVolume: Bool { didSet { save(escalatingVolume, "escalatingVolume") } }
    /// 미리 알림 시점(분)
    var preAlertMinutes: [Int] { didSet { saveJSON(preAlertMinutes, "preAlertMinutes") } }
    /// 마지막 10초 동안 1초마다 짧은 소리
    var countdownBeeps: Bool { didSet { save(countdownBeeps, "countdownBeeps") } }
    /// 남은 시간·끝을 소리 내어 읽기
    var speakAlerts: Bool { didSet { save(speakAlerts, "speakAlerts") } }
    /// 끝나면 화면 가장자리가 번쩍인다
    var flashScreen: Bool { didSet { save(flashScreen, "flashScreen") } }
    /// 끝나면 화면 전체를 덮는 알림
    var fullScreenAlert: Bool { didSet { save(fullScreenAlert, "fullScreenAlert") } }

    var cycleFocusMinutes: Int { didSet { save(cycleFocusMinutes, "cycleFocusMinutes") } }
    var cycleRestMinutes: Int { didSet { save(cycleRestMinutes, "cycleRestMinutes") } }
    var scrollStepMinutes: Int { didSet { save(scrollStepMinutes, "scrollStepMinutes") } }

    var showFloatingWindow: Bool { didSet { save(showFloatingWindow, "showFloatingWindow") } }
    var alwaysOnTop: Bool { didSet { save(alwaysOnTop, "alwaysOnTop") } }
    /// 테마별 배경 진하기·글자 크기. 값이 없으면 테마 기본값.
    var backgroundLevels: [String: Double] { didSet { saveJSON(backgroundLevels, "backgroundLevels") } }
    var textScales: [String: Double] { didSet { saveJSON(textScales, "textScales") } }
    var newTimerPlacement: NewTimerPlacement { didSet { save(newTimerPlacement.rawValue, "newTimerPlacement") } }

    /// 시작할 때·끝날 때 실행할 단축어 이름(비어 있으면 안 함)
    var shortcutOnStart: String { didSet { save(shortcutOnStart, "shortcutOnStart") } }
    var shortcutOnFinish: String { didSet { save(shortcutOnFinish, "shortcutOnFinish") } }
    /// 화면을 잠그면 실행 중인 타이머를 멈추고, 풀면 이어서
    var pauseWhenLocked: Bool { didSet { save(pauseWhenLocked, "pauseWhenLocked") } }
    /// 끝난 타이머를 기록한다(통계)
    var keepHistory: Bool { didSet { save(keepHistory, "keepHistory") } }
    var presets: [Preset] { didSet { saveJSON(presets, "presets") } }

    /// 집중 모드 필터가 켠 값. 사용자가 직접 바꾸는 설정이 아니다.
    var focusFilterMute: Bool { didSet { save(focusFilterMute, "focusFilterMute") } }
    var focusFilterHideFloating: Bool { didSet { save(focusFilterHideFloating, "focusFilterHideFloating") } }

    init(defaults: UserDefaults = AppDefaults.store) {
        self.defaults = defaults
        func value<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            defaults.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
        }
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) as? Bool ?? fallback
        }
        func int(_ key: String, _ fallback: Int) -> Int {
            defaults.object(forKey: key) as? Int ?? fallback
        }
        theme = value("theme", ThemeKind.glassClear)
        accent = value("accent", AccentChoice.orange)
        digitFont = value("digitFont", DigitFont.standard)
        digitWeight = value("digitWeight", DigitWeight.thin)
        func json<T: Decodable>(_ key: String, _ fallback: T) -> T {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } ?? fallback
        }
        timeFormat = json("timeFormat", TimeFormat.standard)
        blinkColon = bool("blinkColon", false)
        menuBarMode = value("menuBarMode", MenuBarMode.digits)
        menuBarShowsCount = bool("menuBarShowsCount", true)
        visualStyle = value("visualStyle", VisualStyle.digits)
        showDigitsWithVisual = bool("showDigitsWithVisual", true)
        colorByTimeLeft = bool("colorByTimeLeft", false)
        showOvertime = bool("showOvertime", false)
        muted = bool("muted", false)
        sound = value("sound", AlarmSound.chime)
        stepSound = value("stepSound", AlarmSound.soft)
        preAlertSound = value("preAlertSound", AlarmSound.soft)
        customSoundName = defaults.string(forKey: "customSoundName").flatMap { $0.isEmpty ? nil : $0 }
        volume = defaults.object(forKey: "volume") as? Double ?? 1.0
        repeatAlarm = bool("repeatAlarm", false)
        escalatingVolume = bool("escalatingVolume", false)
        preAlertMinutes = json("preAlertMinutes", [Int]())
        countdownBeeps = bool("countdownBeeps", false)
        speakAlerts = bool("speakAlerts", false)
        flashScreen = bool("flashScreen", false)
        fullScreenAlert = bool("fullScreenAlert", false)
        cycleFocusMinutes = int("cycleFocusMinutes", 25)
        cycleRestMinutes = int("cycleRestMinutes", 5)
        scrollStepMinutes = int("scrollStepMinutes", 1)
        showFloatingWindow = bool("showFloatingWindow", false)
        alwaysOnTop = bool("alwaysOnTop", true)
        backgroundLevels = json("backgroundLevels", [String: Double]())
        textScales = json("textScales", [String: Double]())
        newTimerPlacement = value("newTimerPlacement", NewTimerPlacement.stack)
        shortcutOnStart = defaults.string(forKey: "shortcutOnStart") ?? ""
        shortcutOnFinish = defaults.string(forKey: "shortcutOnFinish") ?? ""
        pauseWhenLocked = bool("pauseWhenLocked", false)
        keepHistory = bool("keepHistory", true)
        presets = json("presets", [Preset]())
        focusFilterMute = bool("focusFilterMute", false)
        focusFilterHideFloating = bool("focusFilterHideFloating", false)
    }

    /// 지금 테마의 배경 진하기(0~1)
    var backgroundStrength: Double {
        get { backgroundLevels[theme.rawValue] ?? theme.defaultBackground }
        set { backgroundLevels[theme.rawValue] = min(1, max(0, newValue)) }
    }

    /// 지금 테마의 글자 크기 배율(0.7~1.3)
    var textScale: Double {
        get { textScales[theme.rawValue] ?? theme.defaultTextScale }
        set { textScales[theme.rawValue] = min(1.3, max(0.7, newValue)) }
    }

    /// 지금 테마의 배경 진하기·글자 크기가 기본값인지
    var looksDefault: Bool { backgroundLevels[theme.rawValue] == nil && textScales[theme.rawValue] == nil }

    func resetLook() {
        backgroundLevels[theme.rawValue] = nil
        textScales[theme.rawValue] = nil
    }

    /// 바탕이 옅어서 숫자가 배경화면에 묻힐 수 있으면 숫자에 그림자를 준다.
    var digitsNeedShadow: Bool {
        switch theme {
        case .digitsOnly: backgroundStrength < 0.5
        case .glassClear, .glassRegular: false
        case .solidDark, .solidLight, .system: backgroundStrength < 0.4
        }
    }

    /// 지금 소리를 내도 되는지(음소거·집중 모드 필터)
    var soundsAllowed: Bool { !muted && !focusFilterMute }

    /// 앱 언어. 앱 전용 AppleLanguages에 저장하고, 다시 시작해야 바뀐다. 사용 중인 표준 설정 도메인에만 쓴다.
    var language: AppLanguage {
        get {
            let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
            guard let first = (domain?["AppleLanguages"] as? [String])?.first else { return .system }
            return AppLanguage.allCases.first { $0 != .system && $0.rawValue == first } ?? .system
        }
        set {
            if newValue == .system {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.set([newValue.rawValue], forKey: "AppleLanguages")
            }
        }
    }

    var repeatCycle: RepeatCycle {
        RepeatCycle(focus: TimeInterval(max(1, cycleFocusMinutes) * 60),
                    rest: TimeInterval(max(1, cycleRestMinutes) * 60))
    }

    private func save(_ value: some Sendable, _ key: String) {
        defaults.set(value, forKey: key)
    }

    private func saveJSON(_ value: some Encodable, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}

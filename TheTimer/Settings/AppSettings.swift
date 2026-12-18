import AppKit
import Observation
import SwiftUI
import TimerCore

enum ThemeKind: String, CaseIterable, Identifiable {
    case glassClear, glassRegular, solidDark, solidLight, system
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .glassClear: "Clear Glass"
        case .glassRegular: "Frosted Glass"
        case .solidDark: "Dark"
        case .solidLight: "Light"
        case .system: "Match System"
        }
    }

    var isGlass: Bool { self == .glassClear || self == .glassRegular }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case system, orange, red, pink, purple, blue, teal, green, yellow
    var id: String { rawValue }

    var nsColor: NSColor {
        switch self {
        case .system: .controlAccentColor
        case .orange: .systemOrange
        case .red: .systemRed
        case .pink: .systemPink
        case .purple: .systemPurple
        case .blue: .systemBlue
        case .teal: .systemTeal
        case .green: .systemGreen
        case .yellow: .systemYellow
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
    case digits, ring
    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .digits: "Numbers"
        case .ring: "Progress Ring"
        }
    }
}

enum AlarmSound: String, CaseIterable, Identifiable {
    case none, glass, ping, hero, submarine, purr, funk, tink, bottle, blow, frog, pop, morse, sosumi, basso
    var id: String { rawValue }
    /// /System/Library/Sounds 안의 이름
    var systemName: String? { self == .none ? nil : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    var title: String {
        if self == .none { return String(localized: "None") }
        return systemName ?? rawValue
    }
}

extension DisplayStyle {
    var title: LocalizedStringResource {
        switch self {
        case .standard: "Minutes and seconds (24:13)"
        case .minutes: "Minutes only (25′)"
        case .seconds: "Seconds only (1453)"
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
    var displayStyle: DisplayStyle { didSet { save(displayStyle.rawValue, "displayStyle") } }
    var blinkColon: Bool { didSet { save(blinkColon, "blinkColon") } }
    var menuBarMode: MenuBarMode { didSet { save(menuBarMode.rawValue, "menuBarMode") } }

    var showOvertime: Bool { didSet { save(showOvertime, "showOvertime") } }
    var sound: AlarmSound { didSet { save(sound.rawValue, "sound") } }
    var repeatAlarm: Bool { didSet { save(repeatAlarm, "repeatAlarm") } }
    var cycleFocusMinutes: Int { didSet { save(cycleFocusMinutes, "cycleFocusMinutes") } }
    var cycleRestMinutes: Int { didSet { save(cycleRestMinutes, "cycleRestMinutes") } }
    var scrollStepMinutes: Int { didSet { save(scrollStepMinutes, "scrollStepMinutes") } }

    var showFloatingWindow: Bool { didSet { save(showFloatingWindow, "showFloatingWindow") } }
    var alwaysOnTop: Bool { didSet { save(alwaysOnTop, "alwaysOnTop") } }
    var windowOpacity: Double { didSet { save(windowOpacity, "windowOpacity") } }

    init(defaults: UserDefaults = .standard) {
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
        displayStyle = value("displayStyle", DisplayStyle.standard)
        blinkColon = bool("blinkColon", false)
        menuBarMode = value("menuBarMode", MenuBarMode.digits)
        showOvertime = bool("showOvertime", false)
        sound = value("sound", AlarmSound.glass)
        repeatAlarm = bool("repeatAlarm", false)
        cycleFocusMinutes = int("cycleFocusMinutes", 25)
        cycleRestMinutes = int("cycleRestMinutes", 5)
        scrollStepMinutes = int("scrollStepMinutes", 1)
        showFloatingWindow = bool("showFloatingWindow", false)
        alwaysOnTop = bool("alwaysOnTop", true)
        windowOpacity = defaults.object(forKey: "windowOpacity") as? Double ?? 1.0
    }

    var repeatCycle: RepeatCycle {
        RepeatCycle(focus: TimeInterval(max(1, cycleFocusMinutes) * 60),
                    rest: TimeInterval(max(1, cycleRestMinutes) * 60))
    }

    private func save(_ value: some Sendable, _ key: String) {
        defaults.set(value, forKey: key)
    }
}

import ServiceManagement
import SwiftUI
import TimerCore
import UniformTypeIdentifiers

/// 설정 창.
/// - 첫 화면(기본): 미리보기와 카드·칩으로 고르는 것만. 처음 쓰는 사람이 겁먹지 않게.
/// - 세부 설정: 탭(일반 · 모양 · 숫자 형식 · 알림 · 타이머)
struct SettingsView: View {
    @Bindable var settings: AppSettings
    let controller: TimerController
    let windows: WindowCoordinator
    @State private var showDetails = false

    var body: some View {
        NavigationStack {
            BasicSettings(settings: settings, preview: { controller.alerts.preview($0) }) { showDetails = true }
                .navigationDestination(isPresented: $showDetails) {
                    DetailSettings(settings: settings, controller: controller)
                        .navigationTitle(Text("More Settings"))
                }
        }
        .frame(width: 560, height: 680)
    }
}

private struct DetailSettings: View {
    @Bindable var settings: AppSettings
    let controller: TimerController

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralTab(settings: settings) }
            Tab("Appearance", systemImage: "paintpalette") { AppearanceTab(settings: settings) }
            Tab("Format", systemImage: "textformat.123") { FormatTab(settings: settings) }
            Tab("Alerts", systemImage: "bell") { AlertsTab(settings: settings, controller: controller) }
            Tab("Timers", systemImage: "timer") { TimersTab(settings: settings) }
        }
    }
}

// MARK: - Basic

/// 기본 설정: 고르면 바로 미리보기에 보인다. 글은 짧게, 대신 그림으로.
struct BasicSettings: View {
    @Bindable var settings: AppSettings
    /// 소리 미리 듣기
    let preview: (AlarmSound) -> Void
    let openDetails: () -> Void
    /// 화면 없이 그림으로 확인할 때는 스크롤 없이
    var scrolls = true

    var body: some View {
        if scrolls {
            ScrollView { content }
        } else {
            content
        }
    }

    private var content: some View {
            VStack(alignment: .leading, spacing: 22) {
                SettingsPreview(settings: settings)
                    .frame(height: 120)

                section("Theme", systemImage: "paintpalette") {
                    HStack(spacing: 10) {
                        ForEach(ThemeKind.allCases) { theme in
                            ThemeCard(theme: theme, selected: settings.theme == theme) { settings.theme = theme }
                        }
                    }
                }

                section("Style", systemImage: "circle.dashed") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach(VisualStyle.allCases) { style in
                            StyleCard(style: style, settings: settings, selected: settings.visualStyle == style) {
                                settings.visualStyle = style
                            }
                        }
                    }
                    if settings.visualStyle.canShowSmallDigits {
                        Toggle("Show small numbers too", isOn: $settings.showDigitsWithVisual)
                            .toggleStyle(.switch).controlSize(.small)
                    }
                }

                section("Numbers", systemImage: "textformat.123") {
                    FlowLayout(spacing: 8) {
                        ForEach(TimeFormat.presets) { preset in
                            Chip(selected: settings.timeFormat.sameUnits(as: preset.format), help: preset.title) {
                                var f = preset.format
                                f.padLeading = settings.timeFormat.padLeading
                                f.unitLabels = settings.timeFormat.unitLabels
                                f.hideUnitMarks = settings.timeFormat.hideUnitMarks
                                f.hideZeroLeading = settings.timeFormat.hideZeroLeading
                                settings.timeFormat = f
                            } label: {
                                Text(verbatim: sample(preset.format)).monospacedDigit()
                            }
                        }
                        Chip(selected: settings.timeFormat.padLeading, help: "Leading zero (01:00)") {
                            settings.timeFormat.padLeading.toggle()
                        } label: {
                            Label { Text(verbatim: "01:00") } icon: { Image(systemName: "0.square") }
                        }
                        // 단위 기호 빼기: 25′ → 25
                        Chip(selected: settings.timeFormat.hideUnitMarks, help: "No unit marks (25′ → 25)") {
                            settings.timeFormat.hideUnitMarks.toggle()
                        } label: {
                            Label { Text(verbatim: "25′ → 25") } icon: { Image(systemName: "character.cursor.ibeam") }
                        }
                    }
                }

                section("Look", systemImage: "slider.horizontal.3") {
                    VStack(spacing: 10) {
                        sliderRow("Background", low: "circle.dotted", high: "circle.fill",
                                  value: $settings.backgroundStrength, range: 0...1)
                        sliderRow("Text Size", low: "textformat.size.smaller", high: "textformat.size.larger",
                                  value: $settings.textScale, range: 0.7...1.3)
                        HStack(spacing: 8) {
                            ForEach(AccentChoice.allCases) { choice in
                                Button { settings.accent = choice } label: {
                                    Circle().fill(choice.color)
                                        .frame(width: 20, height: 20)
                                        .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: settings.accent == choice ? 2 : 0))
                                        .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                                }
                                .buttonStyle(.plain)
                                .help(Text(choice.title))
                                .accessibilityLabel(Text(choice.title))
                            }
                            Spacer()
                            if !settings.looksDefault {
                                Button("Reset to Default") { settings.resetLook() }
                                    .controlSize(.small)
                            }
                        }
                    }
                }

                section("Sound", systemImage: "speaker.wave.2") {
                    FlowLayout(spacing: 8) {
                        ForEach(AlarmSound.allCases.filter { $0 != .custom }) { sound in
                            Chip(selected: settings.muted ? sound == .none : settings.sound == sound, help: sound.title) {
                                settings.muted = false
                                settings.sound = sound
                                preview(sound)
                            } label: {
                                Label { Text(sound.title) } icon: { Image(systemName: Self.icon(sound)) }
                            }
                        }
                    }
                }

                Button(action: openDetails) {
                    HStack {
                        Image(systemName: "slider.vertical.3").font(.title3).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("More Settings").font(.body.weight(.medium))
                            Text("Format details, alerts, presets, shortcuts, language")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
    }

    private static func icon(_ sound: AlarmSound) -> String {
        switch sound {
        case .none: "bell.slash"
        case .chime: "bell"
        case .bell: "bell.and.waves.left.and.right"
        case .soft: "wind"
        case .pulse: "waveform"
        case .custom: "music.note"
        }
    }

    private func sample(_ format: TimeFormat) -> String {
        var f = format
        f.padLeading = settings.timeFormat.padLeading
        f.unitLabels = settings.timeFormat.unitLabels
        f.hideUnitMarks = settings.timeFormat.hideUnitMarks
        return TimeFormatter.countdown(3930.25, format: f)
    }

    private func section(_ title: LocalizedStringKey, systemImage: String,
                         @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func sliderRow(_ title: LocalizedStringKey, low: String, high: String, value: Binding<Double>,
                           range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title).frame(width: 110, alignment: .leading)
            Image(systemName: low).foregroundStyle(.secondary)
            Slider(value: value, in: range).accessibilityLabel(Text(title))
            Image(systemName: high).foregroundStyle(.secondary)
        }
    }
}

/// 테마 고르기: 그 테마로 칠한 작은 타이머.
private struct ThemeCard: View {
    let theme: ThemeKind
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    LinearGradient(colors: [.indigo.opacity(0.55), .teal.opacity(0.45), .orange.opacity(0.35)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text(verbatim: "9:30")
                        .font(.system(size: 15, weight: .light))
                        .monospacedDigit()
                        .shadow(color: theme == .digitsOnly ? .black.opacity(0.5) : .clear, radius: 2)
                        .frame(width: 58, height: 30)
                        .themedBackground(theme, cornerRadius: 10)
                }
                .frame(width: 72, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
                Text(theme.title).font(.caption2).lineLimit(1).foregroundStyle(selected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(theme.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 모양 고르기: 실제 모양을 작게 그린 카드.
private struct StyleCard: View {
    let style: VisualStyle
    let settings: AppSettings
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let session = TimerSession(status: .paused(remaining: 9 * 60 + 30), total: 25 * 60, canonical: "25m")
        var p = TimerPresentation(item: TimerItem(machine: TimerMachine(session: session), startedAt: .now), now: .now,
                                  alarming: false, format: settings.timeFormat, blinkColon: false,
                                  showOvertime: false, colorByTimeLeft: false)
        p.tone = .normal
        let size = CGSize(width: 104, height: 52)
        return Button(action: action) {
            VStack(spacing: 5) {
                TimerVisual(presentation: p, settings: settings, size: size, cornerRadius: 12,
                            fractionAt: { _ in p.remainingFraction }, styleOverride: style, smallDigitsOverride: false)
                    .frame(width: size.width, height: size.height)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
                    .allowsHitTesting(false)
                Text(style.title).font(.caption2).lineLimit(1).foregroundStyle(selected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(style.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 둥근 칩 하나. 고른 것은 강조색 테두리.
private struct Chip<Label: View>: View {
    let selected: Bool
    var help: LocalizedStringResource? = nil
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    init(selected: Bool, help: LocalizedStringResource? = nil, action: @escaping () -> Void,
         @ViewBuilder label: @escaping () -> Label) {
        self.selected = selected
        self.help = help
        self.action = action
        self.label = label
    }

    init(selected: Bool, help: LocalizedStringKey, action: @escaping () -> Void,
         @ViewBuilder label: @escaping () -> Label) {
        self.selected = selected
        self.help = nil
        self.action = action
        self.label = label
        self.helpKey = help
    }

    private var helpKey: LocalizedStringKey?

    var body: some View {
        Button(action: action) {
            label()
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06), in: Capsule())
                .overlay(Capsule().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    private var helpText: Text {
        if let help { return Text(help) }
        if let helpKey { return Text(helpKey) }
        return Text(verbatim: "")
    }
}

/// 칩을 줄 바꿈하며 늘어놓는다.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                y += row + spacing
                x = 0
                row = 0
            }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += row + spacing
                x = bounds.minX
                row = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

// MARK: - General

private struct GeneralTab: View {
    @Bindable var settings: AppSettings
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var language: AppLanguage = AppSettings.shared.language
    @State private var languageChanged = false

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: language) { _, new in
                    settings.language = new
                    languageChanged = true
                }
                if languageChanged {
                    HStack {
                        Text("Restart The Timer to apply the new language.")
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button("Restart Now") { AppRelauncher.relaunch() }
                    }
                }
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
            }
            Section("Menu Bar") {
                Picker("Show", selection: $settings.menuBarMode) {
                    ForEach(MenuBarMode.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Show number of timers (9:30 ·3)", isOn: $settings.menuBarShowsCount)
                Stepper(value: $settings.scrollStepMinutes, in: 1...30) {
                    Text("Scroll on the menu bar adds \(settings.scrollStepMinutes) min")
                }
            }
            Section("Floating Timer") {
                Toggle("Show floating timer", isOn: $settings.showFloatingWindow)
                Toggle("Keep on top", isOn: $settings.alwaysOnTop)
                Picker("New timers open", selection: $settings.newTimerPlacement) {
                    ForEach(NewTimerPlacement.allCases) { Text($0.title).tag($0) }
                }
                Text("Swipe left or right with two fingers (or press ← →) to flip through stacked timers. Drag a window onto another to merge them.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Pause timers while the screen is locked", isOn: $settings.pauseWhenLocked)
                Toggle("Keep history", isOn: $settings.keepHistory)
            }
        }
        .formStyle(.grouped)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

// MARK: - Appearance

private struct AppearanceTab: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                SettingsPreview(settings: settings)
            }
            Section {
                Picker("Theme", selection: $settings.theme) {
                    ForEach(ThemeKind.allCases) { Text($0.title).tag($0) }
                }
                Picker("Accent", selection: $settings.accent) {
                    ForEach(AccentChoice.allCases) { choice in
                        Label { Text(choice.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(choice.color) }
                            .tag(choice)
                    }
                }
                Picker("Font", selection: $settings.digitFont) {
                    ForEach(DigitFont.allCases) { Text($0.title).tag($0) }
                }
                Picker("Weight", selection: $settings.digitWeight) {
                    ForEach(DigitWeight.allCases) { Text($0.title).tag($0) }
                }
            }
            Section("Style") {
                Picker("Style", selection: $settings.visualStyle) {
                    ForEach(VisualStyle.allCases) { visual in
                        Label { Text(visual.title) } icon: { Image(systemName: visual.symbol) }.tag(visual)
                    }
                }
                Toggle("Show small numbers too", isOn: $settings.showDigitsWithVisual)
                    .disabled(!settings.visualStyle.canShowSmallDigits)
                Toggle("Color by time left", isOn: $settings.colorByTimeLeft)
                Text("The shape slowly turns from sage to sand to coral. Numbers stay neutral until the last minute.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// 설정 창 위쪽의 미리보기: 지금 설정으로 9분 30초 남은 타이머.
struct SettingsPreview: View {
    let settings: AppSettings

    var body: some View {
        let session = TimerSession(status: .paused(remaining: 9 * 60 + 30.25), total: 25 * 60, canonical: "25m")
        var p = TimerPresentation(item: TimerItem(machine: TimerMachine(session: session), startedAt: .now), now: .now,
                                  alarming: false, format: settings.timeFormat, blinkColon: false,
                                  showOvertime: false, colorByTimeLeft: settings.colorByTimeLeft)
        if p.tone == .dimmed { p.tone = settings.colorByTimeLeft ? .timeLeft(0.6) : .normal }
        let height: CGFloat = 76
        let width = max(height, min(380, VisualLayout.minWidth(settings.visualStyle, height: height, text: p.text,
                                                               settings: settings)))
        let w = VisualLayout.aspect(settings.visualStyle, smallDigits: settings.showDigitsWithVisual
                                    && settings.visualStyle.canShowSmallDigits).map { height * $0 } ?? max(width, 190)
        return HStack {
            Spacer()
            TimerVisual(presentation: p, settings: settings, size: CGSize(width: w, height: height),
                        cornerRadius: 24, fractionAt: { _ in p.remainingFraction })
                .frame(width: w, height: height)
                .themedBackground(settings.theme, cornerRadius: 24, strength: settings.backgroundStrength)
            Spacer()
        }
        .padding(.vertical, 6)
        .background(
            LinearGradient(colors: [.indigo.opacity(0.5), .teal.opacity(0.4)], startPoint: .topLeading,
                           endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

// MARK: - Format

private struct FormatTab: View {
    @Bindable var settings: AppSettings

    private let units: [TimeFormat.Unit] = [.days, .hours, .minutes, .seconds]

    var body: some View {
        Form {
            Section {
                SettingsPreview(settings: settings)
            }
            Section("Combination") {
                ForEach(TimeFormat.presets) { preset in
                    Button {
                        var f = preset.format
                        f.padLeading = settings.timeFormat.padLeading
                        f.unitLabels = settings.timeFormat.unitLabels
                        f.hideUnitMarks = settings.timeFormat.hideUnitMarks
                        f.hideZeroLeading = settings.timeFormat.hideZeroLeading
                        settings.timeFormat = f
                    } label: {
                        HStack {
                            Image(systemName: settings.timeFormat.sameUnits(as: preset.format) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(settings.timeFormat.sameUnits(as: preset.format) ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                            Text(preset.title)
                            Spacer()
                            Text(sample(preset.format)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Section("Custom") {
                Picker("Largest unit", selection: Binding(
                    get: { settings.timeFormat.largest },
                    set: { new in
                        var f = settings.timeFormat
                        f.largest = new
                        if f.smallest > new { f.smallest = new }
                        settings.timeFormat = f
                    })) {
                    ForEach(units, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Smallest unit", selection: Binding(
                    get: { settings.timeFormat.smallest },
                    set: { new in
                        var f = settings.timeFormat
                        f.smallest = new
                        if f.largest < new { f.largest = new }
                        settings.timeFormat = f
                    })) {
                    ForEach(units, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Fraction of a second", selection: $settings.timeFormat.fractionDigits) {
                    Text("None").tag(0)
                    Text("0.1").tag(1)
                    Text("0.01").tag(2)
                    Text("0.001").tag(3)
                }
                .disabled(settings.timeFormat.smallest != .seconds)
                Toggle("Switch to a smaller unit near the end (1′ → 59″)", isOn: $settings.timeFormat.followUnits)
                    .disabled(settings.timeFormat.smallest == .seconds)
                Toggle("Leading zero (01:00)", isOn: $settings.timeFormat.padLeading)
                Toggle("Hide empty leading units (0:09:30 → 9:30)", isOn: $settings.timeFormat.hideZeroLeading)
                Toggle("Unit letters (1h 05m)", isOn: $settings.timeFormat.unitLabels)
                Toggle("No unit marks (25′ → 25)", isOn: $settings.timeFormat.hideUnitMarks)
                    .disabled(settings.timeFormat.unitLabels)
                Toggle("Blink colon every second", isOn: $settings.blinkColon)
                    .disabled(settings.timeFormat.smallest != .seconds || settings.timeFormat.unitLabels)
                if settings.timeFormat.effectiveFractionDigits > 0 {
                    Text("Fractions of a second show only in the floating timer. The menu bar stays at whole seconds.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func sample(_ preset: TimeFormat) -> String {
        var f = preset
        f.padLeading = settings.timeFormat.padLeading
        f.unitLabels = settings.timeFormat.unitLabels
        f.hideUnitMarks = settings.timeFormat.hideUnitMarks
        return TimeFormatter.countdown(3930.25, format: f)
    }
}

// MARK: - Alerts

private struct AlertsTab: View {
    @Bindable var settings: AppSettings
    let controller: TimerController
    @State private var importing = false

    private static let preAlertChoices = [1, 2, 5, 10, 15, 30]

    var body: some View {
        Form {
            Section {
                Toggle("Mute all sounds", isOn: $settings.muted)
                LabeledContent("Volume") {
                    HStack {
                        Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                        Slider(value: $settings.volume, in: 0...1)
                        Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                    }
                }
                .disabled(settings.muted)
            }
            Section("When Time's Up") {
                soundPicker("Sound", selection: $settings.sound)
                Toggle("Repeat until dismissed", isOn: $settings.repeatAlarm)
                Toggle("Start quietly and get louder", isOn: $settings.escalatingVolume)
                    .disabled(!settings.repeatAlarm)
                Toggle("Flash the screen edges", isOn: $settings.flashScreen)
                Toggle("Full-screen alert", isOn: $settings.fullScreenAlert)
                Toggle("Show time past the end (+0:42)", isOn: $settings.showOvertime)
            }
            Section("Before the End") {
                LabeledContent("Remind me") {
                    HStack(spacing: 4) {
                        ForEach(Self.preAlertChoices, id: \.self) { minutes in
                            Toggle(isOn: Binding(
                                get: { settings.preAlertMinutes.contains(minutes) },
                                set: { on in
                                    var list = settings.preAlertMinutes.filter { $0 != minutes }
                                    if on { list.append(minutes) }
                                    settings.preAlertMinutes = list.sorted()
                                })) {
                                Text("\(minutes)′")
                            }
                            .toggleStyle(.button)
                        }
                    }
                }
                soundPicker("Reminder sound", selection: $settings.preAlertSound)
                Toggle("Beep each of the last 10 seconds", isOn: $settings.countdownBeeps)
                Toggle("Speak reminders and endings", isOn: $settings.speakAlerts)
            }
            Section("Routines and Repeats") {
                soundPicker("Step change sound", selection: $settings.stepSound)
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            guard case .success(let url) = result, let name = try? SoundLibrary.importCustom(from: url) else { return }
            settings.customSoundName = name
            controller.alerts.preview(.custom)
        }
    }

    private func soundPicker(_ title: LocalizedStringKey, selection: Binding<AlarmSound>) -> some View {
        HStack {
            Picker(title, selection: Binding(
                get: { selection.wrappedValue },
                set: { new in
                    if new == .custom && settings.customSoundName == nil {
                        importing = true
                    } else {
                        selection.wrappedValue = new
                        controller.alerts.preview(new)
                    }
                    if new == .custom { selection.wrappedValue = new }
                })) {
                ForEach(AlarmSound.allCases) { sound in
                    if sound == .custom, let name = settings.customSoundName {
                        Text(verbatim: name).tag(sound)
                    } else {
                        Text(sound.title).tag(sound)
                    }
                }
            }
            if selection.wrappedValue == .custom {
                Button("Choose…") { importing = true }
            }
            Button {
                controller.alerts.preview(selection.wrappedValue)
            } label: {
                Image(systemName: "play.circle")
            }
            .buttonStyle(.borderless)
            .disabled(selection.wrappedValue == .none)
            .help(Text("Preview"))
        }
        .disabled(settings.muted)
    }
}

// MARK: - Timers

private struct TimersTab: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section("Presets") {
                // 줄 번호가 아니라 id로 묶는다. 지우는 순간 남은 줄이 없는 번호를 읽어 앱이 죽던 문제를 막는다.
                ForEach(settings.presets) { preset in
                    PresetRow(preset: binding(for: preset.id)) {
                        withAnimation { settings.presets.removeAll { $0.id == preset.id } }
                    }
                }
                Button {
                    settings.presets.append(Preset(name: "", input: "25m"))
                } label: {
                    Label("Add Preset", systemImage: "plus")
                }
            }
            Section("Repeat Mode (pomo)") {
                Stepper(value: $settings.cycleFocusMinutes, in: 1...180) {
                    Text("Focus \(settings.cycleFocusMinutes) min")
                }
                Stepper(value: $settings.cycleRestMinutes, in: 1...60) {
                    Text("Break \(settings.cycleRestMinutes) min")
                }
            }
            Section {
                TextField("Run shortcut when a timer starts", text: $settings.shortcutOnStart, prompt: Text("Shortcut name"))
                TextField("Run shortcut when a timer ends", text: $settings.shortcutOnFinish, prompt: Text("Shortcut name"))
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("The timer's name is passed as input. Use a Focus filter in System Settings › Focus to mute sounds or hide the floating timer during a Focus.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Input Examples") {
                example("25", "25 minutes")
                example("1h30, 90s, 1:30:00", "durations")
                example("25m Laundry", "a timer with a name")
                example("15:30, 3pm, 오후 3시", "until a time")
                example("2027-01-01, 12-25 9am", "until a date")
                example("pomo, 25/5 x4", "focus and break, repeated")
                example("30s/10s x8", "interval training")
                example("5m Warm-up > 20m Run > 5m Rest", "a routine")
                example("sw", "stopwatch")
                example("next", "until your next calendar event")
                example("+5, -1m", "add or remove time")
            }
        }
        .formStyle(.grouped)
    }

    private func binding(for id: UUID) -> Binding<Preset> {
        Binding(
            get: { settings.presets.first { $0.id == id } ?? Preset(id: id, name: "", input: "") },
            set: { new in
                guard let index = settings.presets.firstIndex(where: { $0.id == id }) else { return }
                settings.presets[index] = new
            })
    }

    private func example(_ input: String, _ meaning: LocalizedStringKey) -> some View {
        LabeledContent {
            Text(meaning).foregroundStyle(.secondary)
        } label: {
            Text(verbatim: input).monospaced()
        }
    }
}

private struct PresetRow: View {
    @Binding var preset: Preset
    let remove: () -> Void
    @State private var choosingColor = false

    private var tint: AccentChoice? { preset.tint.flatMap(AccentChoice.init(rawValue:)) }

    var body: some View {
        HStack(spacing: 8) {
            // 메뉴 안의 그림은 단색으로 그려져 색이 안 보인다. 색 점을 누르면 색 점 팔레트가 뜬다.
            Button { choosingColor = true } label: {
                Circle()
                    .fill(tint?.color ?? Color.secondary.opacity(0.35))
                    .frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help(Text("Color"))
            .accessibilityLabel(Text("Color"))
            .popover(isPresented: $choosingColor, arrowEdge: .bottom) {
                HStack(spacing: 8) {
                    colorDot(nil)
                    ForEach(AccentChoice.allCases.filter { $0 != .system }) { colorDot($0) }
                }
                .padding(10)
            }
            TextField("Name", text: $preset.name, prompt: Text("Name"))
                .labelsHidden()
            TextField("Time", text: $preset.input, prompt: Text("25m"))
                .labelsHidden()
                .monospaced()
                .frame(width: 110)
                .foregroundStyle(InputParser.parse(preset.input) == nil ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            Picker("Sound", selection: Binding(
                get: { preset.sound.flatMap(AlarmSound.init(rawValue:)) },
                set: { preset.sound = $0?.rawValue })) {
                Text("Default Sound").tag(AlarmSound?.none)
                ForEach(AlarmSound.allCases.filter { $0 != .custom }) { Text($0.title).tag(AlarmSound?.some($0)) }
            }
            .labelsHidden()
            .frame(width: 100)
            Button(action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless)
                .help(Text("Remove"))
        }
    }

    private func colorDot(_ choice: AccentChoice?) -> some View {
        Button {
            preset.tint = choice?.rawValue
            choosingColor = false
        } label: {
            Circle()
                .fill(choice?.color ?? Color.secondary.opacity(0.35))
                .frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(Color.primary.opacity(tint == choice ? 0.8 : 0), lineWidth: 2))
                .overlay {
                    if choice == nil { Image(systemName: "slash.circle").font(.system(size: 10)).foregroundStyle(.secondary) }
                }
        }
        .buttonStyle(.plain)
        .help(choice.map { Text($0.title) } ?? Text("Default"))
    }
}

/// 언어를 바꾼 뒤 앱을 다시 연다.
enum AppRelauncher {
    static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

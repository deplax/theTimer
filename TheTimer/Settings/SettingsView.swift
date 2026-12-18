import ServiceManagement
import SwiftUI
import TimerCore
import UniformTypeIdentifiers

/// 설정 창. 탭: 일반 · 모양 · 숫자 형식 · 알림 · 타이머
struct SettingsView: View {
    @Bindable var settings: AppSettings
    let controller: TimerController
    let windows: WindowCoordinator

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralTab(settings: settings) }
            Tab("Appearance", systemImage: "paintpalette") { AppearanceTab(settings: settings) }
            Tab("Format", systemImage: "textformat.123") { FormatTab(settings: settings) }
            Tab("Alerts", systemImage: "bell") { AlertsTab(settings: settings, controller: controller) }
            Tab("Timers", systemImage: "timer") { TimersTab(settings: settings) }
        }
        .frame(width: 520, height: 600)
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
                LabeledContent("Opacity") {
                    Slider(value: $settings.windowOpacity, in: 0.2...1)
                }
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
                Text("Green until half the time is left, yellow until the last 20% or last minute, then red.")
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
                .themedBackground(settings.theme, cornerRadius: 24)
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
                ForEach($settings.presets) { $preset in
                    PresetRow(preset: $preset) {
                        settings.presets.removeAll { $0.id == preset.id }
                    }
                }
                .onMove { settings.presets.move(fromOffsets: $0, toOffset: $1) }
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

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                Button("Default") { preset.tint = nil }
                ForEach(AccentChoice.allCases.filter { $0 != .system }) { choice in
                    Button { preset.tint = choice.rawValue } label: { Text(choice.title) }
                }
            } label: {
                Image(systemName: "circle.fill")
                    .foregroundStyle(preset.tint.flatMap(AccentChoice.init(rawValue:))?.color ?? .secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(Text("Color"))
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

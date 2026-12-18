import ServiceManagement
import SwiftUI
import TimerCore

struct SettingsView: View {
    @Bindable var settings: AppSettings
    let controller: TimerController

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $settings.theme) {
                    ForEach(ThemeKind.allCases) { Text($0.title).tag($0) }
                }
                Picker("Accent Color", selection: $settings.accent) {
                    ForEach(AccentChoice.allCases) { choice in
                        Label { Text(choice.title) } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(choice.color)
                        }
                        .tag(choice)
                    }
                }
                Picker("Typeface", selection: $settings.digitFont) {
                    ForEach(DigitFont.allCases) { Text($0.title).tag($0) }
                }
                Picker("Weight", selection: $settings.digitWeight) {
                    ForEach(DigitWeight.allCases) { Text($0.title).tag($0) }
                }
                preview
            }

            Section("Display") {
                Picker("Format", selection: $settings.displayStyle) {
                    ForEach(DisplayStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Blink colon every second", isOn: $settings.blinkColon)
                Picker("Menu bar shows", selection: $settings.menuBarMode) {
                    ForEach(MenuBarMode.allCases) { Text($0.title).tag($0) }
                }
            }

            Section {
                Toggle("Show overtime after the timer ends", isOn: $settings.showOvertime)
                HStack {
                    Picker("Sound", selection: $settings.sound) {
                        ForEach(AlarmSound.allCases) { Text($0.title).tag($0) }
                    }
                    Button {
                        controller.alarm.preview(settings.sound)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    .buttonStyle(.borderless)
                    .disabled(settings.sound == .none)
                    .help(Text("Preview"))
                }
                Toggle("Repeat sound until dismissed", isOn: $settings.repeatAlarm)
                    .disabled(settings.sound == .none)
            } header: {
                Text("When Time's Up")
            } footer: {
                Text("Overtime counts up from the end, like +0:42.")
            }

            Section {
                Stepper(value: $settings.cycleFocusMinutes, in: 1...180) {
                    LabeledContent("Focus", value: "\(settings.cycleFocusMinutes)m")
                }
                Stepper(value: $settings.cycleRestMinutes, in: 1...60) {
                    LabeledContent("Break", value: "\(settings.cycleRestMinutes)m")
                }
            } header: {
                Text("Repeat Mode")
            } footer: {
                Text("Type “pomo” to use these, or write your own like 50/10.")
            }

            Section("Floating Timer") {
                Toggle("Show floating timer", isOn: $settings.showFloatingWindow)
                Toggle("Keep on top of other windows", isOn: $settings.alwaysOnTop)
                LabeledContent("Opacity") {
                    Slider(value: $settings.windowOpacity, in: 0.2...1)
                }
            }

            Section {
                Stepper(value: $settings.scrollStepMinutes, in: 1...15) {
                    LabeledContent("Scroll step", value: "\(settings.scrollStepMinutes)m")
                }
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("General")
            } footer: {
                Text("Scroll on the menu bar timer to add or remove time.")
            }

            Section("Input Examples") {
                example("25", "25 minutes")
                example("1h 30m · 1.5h · 90s", "Durations")
                example("15:30 · 3pm · 오후 3시", "Until a time of day")
                example("+5 · -1m", "Add or remove time")
                example("25/5 · pomo", "Repeat focus and break")
                example("thetimer://start?d=25m", "URL scheme (also Shortcuts)")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 440, minHeight: 520)
    }

    private var preview: some View {
        let session = TimerSession(status: .paused(remaining: 24 * 60 + 13), total: 1500, canonical: "25m")
        var p = TimerPresentation(session: session, now: .now, alarming: false, style: settings.displayStyle,
                                  blinkColon: false, showOvertime: false)
        p.tone = .normal
        return HStack {
            Spacer()
            TimerDigits(presentation: p, settings: settings, size: 46, onGlass: settings.theme.isGlass)
                .padding(.horizontal, 22)
                .frame(height: 76)
                .themedBackground(settings.theme, cornerRadius: 24)
            Spacer()
        }
        .padding(.vertical, 8)
        .background(
            LinearGradient(colors: [.purple.opacity(0.55), .orange.opacity(0.5), .teal.opacity(0.5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }

    private func example(_ input: String, _ meaning: LocalizedStringKey) -> some View {
        LabeledContent {
            Text(verbatim: input).font(.system(.body, design: .monospaced)).textSelection(.enabled)
        } label: {
            Text(meaning)
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

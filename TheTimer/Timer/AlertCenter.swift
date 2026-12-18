import AppKit
import AVFoundation
import SwiftUI
import TimerCore

/// 끝·단계 전환·미리 알림 때 앱이 하는 일: 소리, 읽어 주기, 화면 번쩍임, 전체 화면 알림.
/// 모든 소리는 설정의 음소거(와 집중 모드 필터)를 따른다.
final class AlertCenter {
    var onAcknowledge: ((UUID?) -> Void)?
    var onSnooze: ((UUID?, TimeInterval) -> Void)?
    /// OS 알림이 이 소리를 낼 수 있는지(그러면 앱은 첫 소리를 내지 않는다).
    var notificationPlays: (AlarmSound) -> Bool = { _ in false }

    private let settings: AppSettings
    private let alarm = AlarmPlayer()
    private let effect = AlarmPlayer()
    private let synthesizer = AVSpeechSynthesizer()
    private var overlay: AlertOverlay?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func finished(_ item: TimerItem, now: Date) {
        let sound = item.sound.flatMap(AlarmSound.init(rawValue:)) ?? settings.sound
        if settings.soundsAllowed, sound != .none {
            let url = SoundLibrary.url(for: sound, settings: settings)
            if !notificationPlays(sound) {
                alarm.play(url, loop: settings.repeatAlarm, volume: settings.volume, escalate: settings.escalatingVolume)
            } else if settings.repeatAlarm {
                // 첫 소리는 OS 알림이 낸다. 겹치지 않게 그 뒤부터 이어서 반복한다.
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(2))
                    guard let self, self.ringing.contains(item.id) else { return }
                    self.alarm.play(url, loop: true, volume: self.settings.volume, escalate: self.settings.escalatingVolume)
                }
            }
        }
        ringing.insert(item.id)
        let name = item.session?.name
        speak(name.map { String(localized: "\($0) is done") } ?? String(localized: "Time's up"))
        if settings.flashScreen { ScreenFlash.flash(color: tint(item)) }
        if settings.fullScreenAlert, !AppDefaults.isSnapshotMode {
            let overlay = self.overlay ?? AlertOverlay()
            overlay.show(title: name ?? String(localized: "Time's up"), subtitle: name == nil ? nil : String(localized: "Time's up"),
                         tint: tint(item),
                         dismiss: { [weak self] in self?.onAcknowledge?(nil) },
                         snooze: { [weak self] in self?.onSnooze?(item.id, 5 * 60) })
            self.overlay = overlay
        }
    }

    private var ringing: Set<UUID> = []

    func stepStarted(_ item: TimerItem) {
        guard let step = item.session?.currentStep else { return }
        if settings.soundsAllowed, !notificationPlays(settings.stepSound) {
            effect.play(SoundLibrary.url(for: settings.stepSound, settings: settings), loop: false, volume: settings.volume)
        }
        speak(NotificationScheduler.stepTitle(step, timer: item.session?.name))
    }

    func preAlert(_ item: TimerItem, minutes: Int) {
        if settings.soundsAllowed {
            effect.play(SoundLibrary.url(for: settings.preAlertSound, settings: settings), loop: false, volume: settings.volume)
        }
        let left = String(localized: "\(minutes) min left")
        speak(item.session?.name.map { "\($0), \(left)" } ?? left)
    }

    func beep() {
        guard settings.soundsAllowed else { return }
        effect.play(SoundLibrary.tick, loop: false, volume: settings.volume * 0.6)
    }

    /// 확인한 타이머의 알람을 멈춘다. 다른 타이머가 아직 울리면 소리는 둔다.
    func stopAlarm(_ id: UUID, othersRinging: Bool) {
        ringing.remove(id)
        if !othersRinging {
            alarm.stop()
            overlay?.hide()
        }
    }

    func preview(_ sound: AlarmSound) {
        effect.play(SoundLibrary.url(for: sound, settings: settings), loop: false, volume: settings.volume)
    }

    private func speak(_ text: String) {
        guard settings.speakAlerts, settings.soundsAllowed, !AppDefaults.isSnapshotMode else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.preferredLanguages.first)
        utterance.volume = Float(settings.volume)
        synthesizer.speak(utterance)
    }

    private func tint(_ item: TimerItem) -> NSColor {
        (item.tint.flatMap(AccentChoice.init(rawValue:)) ?? settings.accent).nsColor
    }
}

/// 화면 가장자리를 두 번 번쩍인다. 클릭은 그대로 아래로 지나간다.
enum ScreenFlash {
    private static var windows: [NSWindow] = []

    static func flash(color: NSColor) {
        guard !AppDefaults.isSnapshotMode else { return }
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.ignoresMouseEvents = true
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: FlashView(color: Color(nsColor: color)))
            window.orderFrontRegardless()
            return window
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            windows.forEach { $0.orderOut(nil) }
            windows = []
        }
    }

    private struct FlashView: View {
        let color: Color
        @State private var on = false

        var body: some View {
            Rectangle()
                .strokeBorder(color, lineWidth: 14)
                .blur(radius: 10)
                .opacity(on ? 0.9 : 0)
                .ignoresSafeArea()
                .task {
                    for _ in 0..<2 {
                        withAnimation(.easeOut(duration: 0.25)) { on = true }
                        try? await Task.sleep(for: .milliseconds(450))
                        withAnimation(.easeIn(duration: 0.4)) { on = false }
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                }
        }
    }
}

/// 화면 전체를 덮는 끝 알림. Return·Esc·클릭으로 끄고, "5분 더"로 미룬다.
final class AlertOverlay {
    private var window: OverlayWindow?

    func show(title: String, subtitle: String?, tint: NSColor, dismiss: @escaping () -> Void, snooze: @escaping () -> Void) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let window = self.window ?? OverlayWindow(contentRect: screen.frame, styleMask: .borderless,
                                                 backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.onDismiss = dismiss
        window.contentView = NSHostingView(rootView: OverlayView(title: title, subtitle: subtitle, tint: Color(nsColor: tint),
                                                                 dismiss: dismiss, snooze: snooze))
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    func hide() {
        window?.orderOut(nil)
    }

    final class OverlayWindow: NSWindow {
        var onDismiss: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { onDismiss?() }
        override func keyDown(with event: NSEvent) {
            if event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 49 { onDismiss?() } else { super.keyDown(with: event) }
        }
    }

    private struct OverlayView: View {
        let title: String
        let subtitle: String?
        let tint: Color
        let dismiss: () -> Void
        let snooze: () -> Void

        var body: some View {
            ZStack {
                Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                Rectangle().fill(Color.black.opacity(0.35)).ignoresSafeArea()
                VStack(spacing: 28) {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 64, weight: .light))
                        .foregroundStyle(tint)
                        .symbolEffect(.wiggle, options: .repeating)
                    Text(title)
                        .font(.system(size: 64, weight: .thin))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    if let subtitle {
                        Text(subtitle).font(.title2).foregroundStyle(.white.opacity(0.7))
                    }
                    HStack(spacing: 16) {
                        Button(action: snooze) { Text("5 More Minutes").frame(minWidth: 140) }
                            .controlSize(.extraLarge)
                            .buttonStyle(.glass)
                        Button(action: dismiss) { Text("Dismiss").frame(minWidth: 140) }
                            .controlSize(.extraLarge)
                            .buttonStyle(.glassProminent)
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(60)
            }
            .contentShape(Rectangle())
            .environment(\.colorScheme, .dark)
        }
    }
}

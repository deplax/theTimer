import AppKit

/// 앱이 켜져 있을 때 알람 소리를 낸다. "끌 때까지 반복"이면 확인할 때까지(최대 10분) 반복한다.
final class AlarmPlayer {
    private var sound: NSSound?
    private var cutoff: Timer?
    private static let maxLoopDuration: TimeInterval = 10 * 60

    func play(_ choice: AlarmSound, loop: Bool) {
        stop()
        guard let name = choice.systemName, let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.loops = loop
        sound.play()
        self.sound = sound
        if loop {
            cutoff = Timer.scheduledTimer(withTimeInterval: Self.maxLoopDuration, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            }
        }
    }

    func preview(_ choice: AlarmSound) {
        play(choice, loop: false)
    }

    func stop() {
        cutoff?.invalidate()
        cutoff = nil
        sound?.stop()
        sound = nil
    }
}

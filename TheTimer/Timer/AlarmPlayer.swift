import AppKit

/// 앱이 직접 내는 소리. 반복(최대 10분)·점점 크게·앱 안 볼륨.
final class AlarmPlayer {
    private var sound: NSSound?
    private var cutoff: Timer?
    private var ramp: Timer?
    private static let maxLoopDuration: TimeInterval = 10 * 60

    var isPlaying: Bool { sound?.isPlaying == true }

    func play(_ url: URL?, loop: Bool, volume: Double, escalate: Bool = false) {
        stop()
        guard !AppDefaults.isSnapshotMode, let url, let sound = NSSound(contentsOf: url, byReference: true) else { return }
        sound.loops = loop
        let target = Float(max(0, min(1, volume)))
        sound.volume = escalate ? target * 0.15 : target
        sound.play()
        self.sound = sound
        if escalate {
            // 30초에 걸쳐 15% → 100%
            let start = Date.now
            ramp = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    let t = min(1, Date.now.timeIntervalSince(start) / 30)
                    self?.sound?.volume = target * Float(0.15 + 0.85 * t)
                    if t >= 1 { self?.ramp?.invalidate() }
                }
            }
        }
        if loop {
            cutoff = Timer.scheduledTimer(withTimeInterval: Self.maxLoopDuration, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            }
        }
    }

    func stop() {
        cutoff?.invalidate()
        cutoff = nil
        ramp?.invalidate()
        ramp = nil
        sound?.stop()
        sound = nil
    }
}

/// 소리 파일 찾기: 앱에 든 소리, 또는 사용자가 고른 파일(앱 컨테이너의 Application Support/Sounds).
enum SoundLibrary {
    static func url(for sound: AlarmSound, settings: AppSettings) -> URL? {
        switch sound {
        case .none: nil
        case .custom: settings.customSoundName.map { customFolder.appendingPathComponent($0) }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        default: sound.fileName.flatMap { Bundle.main.url(forResource: $0, withExtension: "wav") }
        }
    }

    static var tick: URL? { Bundle.main.url(forResource: "Tick", withExtension: "wav") }

    static var customFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Sounds", isDirectory: true)
    }

    /// 사용자가 고른 소리 파일을 앱 안으로 복사한다. 원본이 지워져도 계속 울린다.
    static func importCustom(from source: URL) throws -> String {
        let fm = FileManager.default
        try fm.createDirectory(at: customFolder, withIntermediateDirectories: true)
        for old in (try? fm.contentsOfDirectory(at: customFolder, includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: old)
        }
        let name = source.lastPathComponent
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        try fm.copyItem(at: source, to: customFolder.appendingPathComponent(name))
        return name
    }
}

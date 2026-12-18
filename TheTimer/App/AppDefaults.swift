import Foundation

/// 앱 설정·상태를 저장하는 곳.
/// 디버그 스냅샷 모드에서는 별도 저장소를 써서, 사용 중인 앱의 설정을 건드리지 않는다.
enum AppDefaults {
    static let isSnapshotMode: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.environment["THETIMER_SNAPSHOT"] == "1"
        #else
        false
        #endif
    }()

    static let store: UserDefaults = isSnapshotMode
        ? UserDefaults(suiteName: "com.deplax.thetimer.snapshot") ?? .standard
        : .standard
}

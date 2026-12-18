#if DEBUG
import AppKit

/// 개발용: `THETIMER_SNAPSHOT=1`로 실행하면 열린 창들을 PNG로 저장하고 종료한다.
/// 저장 위치는 샌드박스 컨테이너의 tmp/snapshots. (유리 효과는 시스템이 합성하므로 찍히지 않는다)
enum DebugSnapshot {
    static var extraLog = ""
    static var retained: [NSWindow] = []
    static func runIfRequested(open: @escaping @MainActor (String) -> Void) {
        let env = ProcessInfo.processInfo.environment
        guard env["THETIMER_SNAPSHOT"] == "1" else { return }
        let targets = (env["THETIMER_SNAPSHOT_OPEN"] ?? "").split(separator: ",").map(String.init)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            for target in targets {
                open(target)
                try? await Task.sleep(for: .seconds(1))
            }
            try? await Task.sleep(for: .seconds(1))
            let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("snapshots")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var log = extraLog
            for (i, window) in NSApp.windows.enumerated() {
                log += "\(i) \(type(of: window)) visible=\(window.isVisible) frame=\(window.frame) level=\(window.level.rawValue)\n"
                guard window.isVisible else { continue }
                guard let view = window.contentView?.superview ?? window.contentView,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                let name = "\(i)-\(String(describing: type(of: window)))-\(Int(view.bounds.width))x\(Int(view.bounds.height)).png"
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name))
            }
            try? log.write(to: dir.appendingPathComponent("windows.txt"), atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }
}
#endif

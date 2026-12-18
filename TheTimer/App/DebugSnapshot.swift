#if DEBUG
import AppKit
import SwiftUI
import TimerCore
import UserNotifications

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

/// 개발용: `THETIMER_RENDER_VISUALS=1`로 실행하면 창을 띄우지 않고 모양별 그림을 PNG로 그린 뒤 종료한다.
/// 결과: 샌드박스 컨테이너의 tmp/visuals/
enum DebugVisualRender {
    static var isRequested: Bool { ProcessInfo.processInfo.environment["THETIMER_RENDER_VISUALS"] == "1" }

    static func run() {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("visuals")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let settings = AppSettings(defaults: UserDefaults(suiteName: "com.deplax.thetimer.render")!)
        settings.theme = .solidDark
        let session = TimerSession(status: .paused(remaining: 9 * 60 + 30), total: 25 * 60, canonical: "25m")
        var p = TimerPresentation(item: TimerItem(machine: TimerMachine(session: session), startedAt: .now), now: .now,
                                  alarming: false, format: .standard, blinkColon: false, showOvertime: false,
                                  colorByTimeLeft: false)
        p.tone = .normal
        for small in [true, false] {
            for style in VisualStyle.allCases {
                settings.visualStyle = style
                settings.showDigitsWithVisual = small
                // 창 크기 규칙(VisualLayout)이 고르는 크기로 그린다.
                let h: CGFloat = 110
                let size = CGSize(width: VisualLayout.aspect(style, smallDigits: small && style.canShowSmallDigits).map { h * $0 }
                                    ?? VisualLayout.minWidth(style, height: h, text: p.text, settings: settings), height: h)
                let view = TimerVisual(presentation: p, settings: settings, size: size, cornerRadius: 30,
                                       fractionAt: { _ in p.remainingFraction })
                    .frame(width: size.width, height: size.height)
                    .themedBackground(.solidDark, cornerRadius: 30)
                    .environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                   let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent("\(small ? "a" : "b")-\(style.rawValue).png"))
                }
            }
        }
        for (name, image) in [("menubar-ring", RingImage.make(progress: 0.62, faded: false)),
                              ("menubar-pie", RingImage.pie(progress: 0.62, faded: false))] {
            let big = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
                NSColor.white.setFill(); rect.fill(); image.draw(in: rect); return true
            }
            if let tiff = big.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent(name + ".png"))
            }
        }
        // 남은 시간 색: 시작 · 절반 · 4/5 지점 · 마지막 1분
        settings.colorByTimeLeft = true
        for (i, remaining) in [1500.0, 750, 300, 42].enumerated() {
            let session = TimerSession(status: .running(end: .now + remaining), total: 25 * 60, canonical: "25m")
            let q = TimerPresentation(item: TimerItem(machine: TimerMachine(session: session), startedAt: .now), now: .now,
                                      alarming: false, format: .standard, blinkColon: false, showOvertime: false,
                                      colorByTimeLeft: true)
            for style in [VisualStyle.ring, .digits, .bar] {
                settings.visualStyle = style
                settings.showDigitsWithVisual = true
                let h: CGFloat = 110
                let size = CGSize(width: VisualLayout.minWidth(style, height: h, text: q.text, settings: settings), height: h)
                let view = TimerVisual(presentation: q, settings: settings, size: size, cornerRadius: 30,
                                       fractionAt: { _ in q.remainingFraction })
                    .frame(width: size.width, height: size.height)
                    .themedBackground(.solidDark, cornerRadius: 30)
                    .environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                   let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent("color-\(style.rawValue)-\(i).png"))
                }
            }
        }
        // 설정 첫 화면(타이머·알림은 만들지 않는다)
        settings.theme = .glassClear
        settings.visualStyle = .ring
        settings.colorByTimeLeft = false
        let basic = BasicSettings(settings: settings, preview: { _ in }, openDetails: {}, scrolls: false)
            .frame(width: 560)
            .background(Color(nsColor: .windowBackgroundColor))
        let basicRenderer = ImageRenderer(content: basic)
        basicRenderer.scale = 1
        if let image = basicRenderer.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("settings-basic.png"))
        }
        writeFormatSamples(to: dir)
        NSApp.terminate(nil)
    }

    /// 형식 조합별 표시 예와 번역 몇 개를 텍스트로 남긴다.
    private static func writeFormatSamples(to dir: URL) {
        var out = ""
        let values: [TimeInterval] = [59.4, 60, 570.25, 3930, 176_400]
        for value in values {
            out += "== " + String(value) + "\n"
            for preset in TimeFormat.presets {
                for (pad, labels) in [(false, false), (true, false), (false, true)] {
                    var f = preset.format
                    f.padLeading = pad
                    f.unitLabels = labels
                    let tag: String = preset.id + (pad ? " pad" : "") + (labels ? " labels" : "")
                    let text: String = TimeFormatter.countdown(value, format: f)
                    out += tag + ": " + text + "\n"
                }
            }
        }
        for lang in ["ko", "ja", "de", "zh-Hant"] {
            if let path = Bundle.main.path(forResource: lang, ofType: "lproj"), let b = Bundle(path: path) {
                out += "\(lang): " + ["Ring with Numbers Inside", "Color by time left", "Silent", "Stack in One Window"]
                    .map { b.localizedString(forKey: $0, value: nil, table: nil) }.joined(separator: " | ") + "\n"
            }
        }
        // ⌘W: 화면에 띄우지 않은 플로팅 패널에 키 이벤트를 넣어 숨기기 경로를 확인한다.
        let panel = FloatingPanel()
        var hidden = false
        panel.onHide = { hidden = true }
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                        windowNumber: panel.windowNumber, context: nil, characters: "w",
                                        charactersIgnoringModifiers: "w", isARepeat: false, keyCode: 13) {
            panel.sendEvent(event)
        }
        out += "cmd-w hides: " + String(hidden) + "\n"
        var newTimer = false
        panel.onNewTimer = { newTimer = true }
        if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                        windowNumber: panel.windowNumber, context: nil, characters: "n",
                                        charactersIgnoringModifiers: "n", isARepeat: false, keyCode: 45) {
            panel.sendEvent(event)
        }
        out += "cmd-n new timer: " + String(newTimer) + "\n"
        // 정지 = 처음으로: 25분 타이머를 3분 돌린 뒤 정지한 상태
        var m = TimerMachine()
        let t0 = Date.now
        if let parsed = InputParser.parse("25m", now: t0) {
            m.apply(parsed, now: t0)
            out += "fresh at start: \(m.session?.isAtStart ?? false)\n"
            m.pause(now: t0.addingTimeInterval(180))
            out += "paused mid at start: \(m.session?.isAtStart ?? true)\n"
            var r = TimerMachine(); r.apply(parsed, now: t0); r.pause(now: t0)
            out += "stopped at start: \(r.session?.isAtStart ?? false) shows " + TimeFormatter.countdown(r.session?.remaining(at: t0) ?? 0) + "\n"
        }
        // 스크롤로 넘기기: 휠(줄 단위) 3칸, 부드러운 스크롤(픽셀 단위, 단계 없음) 3번
        var pages: [Int] = []
        panel.onPage = { pages.append($0) }
        func scroll(lines: Int32, pixels: Int32, precise: Bool) {
            let unit: CGScrollEventUnit = precise ? .pixel : .line
            guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: unit, wheelCount: 1,
                                   wheel1: precise ? pixels : lines, wheel2: 0, wheel3: 0),
                  let event = NSEvent(cgEvent: cg) else { out += "scroll event nil\n"; return }
            out += "scroll type=\(event.type.rawValue) dy=\(event.scrollingDeltaY) precise=\(event.hasPreciseScrollingDeltas) phase=\(event.phase.rawValue) momentum=\(event.momentumPhase.rawValue)\n"
            panel.sendEvent(event)
        }
        for _ in 0..<3 {
            scroll(lines: -1, pixels: 0, precise: false)
            Thread.sleep(forTimeInterval: 0.2)
        }
        out += "wheel pages: \(pages)\n"
        pages = []
        for _ in 0..<3 {
            for _ in 0..<4 { scroll(lines: 0, pixels: -12, precise: true) }
            Thread.sleep(forTimeInterval: 0.4)
        }
        out += "smooth pages: \(pages)\n"
        pages = []
        for _ in 0..<30 {
            scroll(lines: 0, pixels: -10, precise: true)
            Thread.sleep(forTimeInterval: 0.05)
        }
        out += "smooth continuous 1.5s pages: \(pages)\n"
        let sliderItem = MenuSlider.item(title: "Background", low: "circle.dotted", high: "circle.fill",
                                         range: 0...1, value: 0.3) { _ in }
        if let view = sliderItem.view {
            view.setFrameSize(NSSize(width: 260, height: view.frame.height))
            view.layoutSubtreeIfNeeded()
            func dump(_ v: NSView, _ depth: Int) {
                out += String(repeating: "  ", count: depth) + String(describing: type(of: v)) + " " + NSStringFromRect(v.frame) + "\n"
                for sub in v.subviews { dump(sub, depth + 1) }
            }
            dump(view, 0)
        }
        try? out.write(to: dir.appendingPathComponent("formats.txt"), atomically: true, encoding: .utf8)
    }
}

/// 개발용: `THETIMER_NOTIFY_TEST=1`로 실행하면 화면 없이 알림 권한·예약·전달을 확인하고 결과를 남긴 뒤 종료한다.
/// 결과: 샌드박스 컨테이너의 tmp/notify-test.txt
final class DebugNotificationTest: NSObject, UNUserNotificationCenterDelegate {
    static let shared = DebugNotificationTest()
    private var log = ""
    private var presented = false

    static var isRequested: Bool { ProcessInfo.processInfo.environment["THETIMER_NOTIFY_TEST"] == "1" }

    func run() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        Task { @MainActor in
            let before = await center.notificationSettings()
            write("authorization=\(before.authorizationStatus.rawValue) (0 notDetermined, 1 denied, 2 authorized, 3 provisional)")
            write("alert=\(before.alertSetting.rawValue) sound=\(before.soundSetting.rawValue) notificationCenter=\(before.notificationCenterSetting.rawValue) style=\(before.alertStyle.rawValue) (style 0 none, 1 banner, 2 alert)")
            if before.authorizationStatus == .notDetermined {
                let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
                write("requested authorization, granted=\(granted)")
            }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Time's up")
            content.body = "The Timer — notification test"
            content.sound = NotificationScheduler.notificationSound(.chime)
            write("bundled sound found=\(Bundle.main.url(forResource: "Chime", withExtension: "wav") != nil)")
            let request = UNNotificationRequest(identifier: "debug.notify-test", content: content,
                                                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false))
            do {
                try await center.add(request)
                write("scheduled OK")
            } catch {
                write("schedule FAILED: \(error)")
            }
            try? await Task.sleep(for: .seconds(5))
            let delivered = await center.deliveredNotifications().map(\.request.identifier)
            let pending = await center.pendingNotificationRequests().map(\.identifier)
            write("willPresent called=\(presented)")
            write("delivered contains test=\(delivered.contains("debug.notify-test")) delivered=\(delivered) pending=\(pending)")
            try? log.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("notify-test.txt"),
                           atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }

    private func write(_ line: String) { log += line + "\n" }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        await MainActor.run { presented = true }
        return [.banner, .list, .sound]
    }
}
#endif

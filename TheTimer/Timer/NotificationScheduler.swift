import Foundation
import TimerCore
import UserNotifications

/// 끝나는 시각에 OS 알림을 미리 예약한다. 앱이 꺼지거나 느려져도 알림은 제시간에 온다. (이전 앱의 B5)
/// 알림 권한 요청과 알림 처리는 이 객체 하나만 한다. (이전 앱의 B8: 두 군데서 요청하고 delegate를 덮어쓰던 문제)
final class NotificationScheduler: NSObject, UNUserNotificationCenterDelegate {
    enum Action {
        case snooze(TimeInterval)
        case dismiss
        case open
    }

    /// 알림의 버튼을 눌렀을 때. 두 번째 값은 그 알림의 타이머.
    var onAction: ((Action, UUID?) -> Void)?

    private let center = UNUserNotificationCenter.current()
    private var requestedAuthorization = false
    /// OS 알림이 소리를 낼 수 있는지. 아니면 앱이 직접 소리를 낸다.
    private(set) var canPlaySound = false
    private static let categoryID = "timer.end"
    private static let snoozeID = "snooze.5m"
    private static let dismissID = "dismiss"
    private nonisolated static let timerKey = "timerID"
    /// OS가 앱 하나에 허락하는 예약 수(64)보다 넉넉히 적게.
    private static let maxTotalRequests = 56

    override init() {
        super.init()
        guard !AppDefaults.isSnapshotMode else { return }
        center.delegate = self
        let snooze = UNNotificationAction(identifier: Self.snoozeID,
                                          title: String(localized: "5 More Minutes"), options: [])
        let dismiss = UNNotificationAction(identifier: Self.dismissID,
                                           title: String(localized: "Dismiss"), options: [])
        let category = UNNotificationCategory(identifier: Self.categoryID, actions: [snooze, dismiss],
                                              intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
        Task { await refreshAuthorization() }
    }

    func refreshAuthorization() async {
        let settings = await center.notificationSettings()
        canPlaySound = (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
            && settings.soundSetting == .enabled
    }

    /// 알림 소리: 앱 번들 안의 전용 소리 파일. 사용자 파일·무음이면 nil(사용자 파일은 앱이 직접 낸다).
    static func notificationSound(_ choice: AlarmSound) -> UNNotificationSound? {
        guard let name = choice.fileName else { return nil }
        guard Bundle.main.url(forResource: name, withExtension: "wav") != nil else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(name + ".wav"))
    }

    /// 이 소리를 OS 알림이 낼 수 있는지. 아니면 앱이 낸다.
    func notificationPlays(_ sound: AlarmSound) -> Bool {
        canPlaySound && sound.fileName != nil
    }

    /// 처음 타이머를 시작할 때 한 번만 묻는다. 앱을 켜자마자 묻지 않는다.
    func requestAuthorizationIfNeeded() async {
        guard !requestedAuthorization, !AppDefaults.isSnapshotMode else { return }
        requestedAuthorization = true
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await refreshAuthorization()
    }

    func reschedule(items: [TimerItem], settings: AppSettings, now: Date) {
        // 스냅샷 모드는 사용 중인 앱과 알림 센터를 같이 쓰므로 건드리지 않는다.
        guard !AppDefaults.isSnapshotMode else { return }
        center.removeAllPendingNotificationRequests()
        Task { await refreshAuthorization() }
        guard !items.isEmpty else {
            center.removeAllDeliveredNotifications()
            return
        }
        let allowed = settings.soundsAllowed
        let perTimer = max(2, Self.maxTotalRequests / items.count - settings.preAlertMinutes.count)

        for item in items {
            guard let session = item.session else { continue }
            let endSound = item.sound.flatMap(AlarmSound.init(rawValue:)) ?? settings.sound
            let title = session.name

            for (i, boundary) in item.machine.upcomingBoundaries(limit: perTimer).enumerated() {
                let content = UNMutableNotificationContent()
                if let step = boundary.nextStep {
                    content.title = Self.stepTitle(step, timer: title)
                    content.body = InputParser.durationCanonical(step.length)
                    content.sound = allowed ? Self.notificationSound(settings.stepSound) : nil
                } else {
                    content.title = title.map { String(localized: "\($0) — Time's up") } ?? String(localized: "Time's up")
                    content.body = session.canonical
                    content.categoryIdentifier = Self.categoryID
                    content.sound = allowed ? Self.notificationSound(endSound) : nil
                }
                add(content, id: "t.\(item.id.uuidString).\(i)", timer: item.id, at: boundary.date, now: now)
            }

            // 미리 알림: 소리는 앱이 낸다(배너만).
            if let end = session.finalEnd {
                for minutes in settings.preAlertMinutes where session.total > TimeInterval(minutes * 60) {
                    let content = UNMutableNotificationContent()
                    content.title = String(localized: "\(minutes) min left")
                    content.body = title ?? session.canonical
                    add(content, id: "t.\(item.id.uuidString).p\(minutes)", timer: item.id,
                        at: end.addingTimeInterval(-TimeInterval(minutes * 60)), now: now)
                }
            }
        }
    }

    private func add(_ content: UNMutableNotificationContent, id: String, timer: UUID, at date: Date, now: Date) {
        let interval = date.timeIntervalSince(now)
        guard interval > 0 else { return }
        content.userInfo = [Self.timerKey: timer.uuidString]
        content.threadIdentifier = timer.uuidString
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { error in
            if let error { NSLog("TheTimer: failed to schedule notification: \(error)") }
        }
    }

    static func stepTitle(_ step: TimerStep, timer: String?) -> String {
        let stepName = step.name ?? (step.isRest ? String(localized: "Break time") : String(localized: "Back to focus"))
        return timer.map { "\($0) — \(stepName)" } ?? stepName
    }

    /// 정지한 타이머의 지난 알림을 알림 센터에서 지운다.
    func removeDelivered(for id: UUID) {
        guard !AppDefaults.isSnapshotMode else { return }
        let key = Self.timerKey
        let target = id.uuidString
        Task {
            let list = await center.deliveredNotifications()
            let ids = list.filter { ($0.request.content.userInfo[key] as? String) == target }.map(\.request.identifier)
            center.removeDeliveredNotifications(withIdentifiers: ids)
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    /// 앱이 앞에 있을 때도 앞에 없을 때와 똑같이 배너와 소리를 낸다.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let timer = (response.notification.request.content.userInfo[Self.timerKey] as? String).flatMap(UUID.init)
        await MainActor.run {
            switch action {
            case Self.snoozeID: onAction?(.snooze(5 * 60), timer)
            case Self.dismissID, UNNotificationDismissActionIdentifier: onAction?(.dismiss, timer)
            default: onAction?(.open, timer)
            }
        }
    }
}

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

    var onAction: ((Action) -> Void)?

    private let center = UNUserNotificationCenter.current()
    private var requestedAuthorization = false
    private static let categoryID = "timer.end"
    private static let snoozeID = "snooze.5m"
    private static let dismissID = "dismiss"
    private static let maxRequests = 8
    private static func requestID(_ i: Int) -> String { "timer.boundary.\(i)" }

    override init() {
        super.init()
        center.delegate = self
        let snooze = UNNotificationAction(identifier: Self.snoozeID,
                                          title: String(localized: "5 More Minutes"), options: [])
        let dismiss = UNNotificationAction(identifier: Self.dismissID,
                                           title: String(localized: "Dismiss"), options: [])
        let category = UNNotificationCategory(identifier: Self.categoryID, actions: [snooze, dismiss],
                                              intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
    }

    /// 처음 타이머를 시작할 때 한 번만 묻는다. 앱을 켜자마자 묻지 않는다.
    func requestAuthorizationIfNeeded() async {
        guard !requestedAuthorization else { return }
        requestedAuthorization = true
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func reschedule(for machine: TimerMachine, sound: Bool, now: Date) {
        center.removePendingNotificationRequests(withIdentifiers: (0..<Self.maxRequests).map(Self.requestID))
        guard let session = machine.session else {
            center.removeAllDeliveredNotifications()
            return
        }
        for (i, boundary) in machine.upcomingBoundaries(limit: Self.maxRequests).enumerated() {
            let interval = boundary.date.timeIntervalSince(now)
            guard interval > 0 else { continue }
            let content = UNMutableNotificationContent()
            switch boundary.nextPhase {
            case nil:
                content.title = String(localized: "Time's up")
                content.body = session.canonical
                content.categoryIdentifier = Self.categoryID
            case .rest?:
                content.title = String(localized: "Focus done — take a break")
                content.body = InputParser.durationCanonical(boundary.nextLength)
            case .focus?:
                content.title = String(localized: "Break over — back to focus")
                content.body = InputParser.durationCanonical(boundary.nextLength)
            }
            content.sound = sound ? .default : nil
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            center.add(UNNotificationRequest(identifier: Self.requestID(i), content: content, trigger: trigger))
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    /// 앱이 켜져 있으면 배너만 띄우고 소리는 앱이 직접 낸다(사용자가 고른 소리, 반복 옵션).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let id = response.actionIdentifier
        await MainActor.run {
            switch id {
            case Self.snoozeID: onAction?(.snooze(5 * 60))
            case Self.dismissID, UNNotificationDismissActionIdentifier: onAction?(.dismiss)
            default: onAction?(.open)
            }
        }
    }
}

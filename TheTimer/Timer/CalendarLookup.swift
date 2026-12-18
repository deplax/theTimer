import EventKit
import Foundation

/// "다음 일정까지" 타이머: 캘린더에서 지금 이후 가장 먼저 시작하는 일정(종일 일정 제외).
enum CalendarLookup {
    struct Event: Sendable {
        let title: String
        let start: Date
    }

    struct LookupError: Error {
        let message: String
    }

    static func nextEvent(within days: Int = 7) async -> Result<Event, LookupError> {
        let store = EKEventStore()
        let granted: Bool
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            granted = true
        case .notDetermined:
            granted = (try? await store.requestFullAccessToEvents()) ?? false
        default:
            granted = false
        }
        guard granted else {
            return .failure(LookupError(message: String(localized: "Allow calendar access in System Settings")))
        }
        let now = Date.now
        let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(TimeInterval(days) * 86400),
                                                 calendars: nil)
        let next = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.startDate > now.addingTimeInterval(1) }
            .min { $0.startDate < $1.startDate }
        guard let next else { return .failure(LookupError(message: String(localized: "No upcoming events"))) }
        return .success(Event(title: next.title ?? String(localized: "Next event"), start: next.startDate))
    }
}

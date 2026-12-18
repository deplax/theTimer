import Foundation
import TimerCore
import WidgetKit

/// 타이머 상태가 바뀔 때 위젯용 스냅샷을 쓰고 위젯을 새로 그리게 한다.
enum WidgetBridge {
    static func publish(items: [TimerItem], primary: UUID?) {
        guard !AppDefaults.isSnapshotMode, WidgetSnapshot.groupID != nil else { return }
        let now = Date.now
        let ordered = items.sorted { a, _ in a.id == primary }
        let entries = ordered.compactMap { item -> WidgetSnapshot.Entry? in
            guard let s = item.session else { return nil }
            var end: Date?
            var start: Date?
            switch s.status {
            case .running(let e): end = e
            case .counting(let st): start = st
            default: break
            }
            return WidgetSnapshot.Entry(id: item.id, name: s.name, label: s.canonical, end: end,
                                        remaining: s.remaining(at: now), total: s.total, paused: s.isPaused,
                                        finished: s.isFinished, stopwatchStart: start, elapsed: s.elapsed(at: now),
                                        isRest: s.phase == .rest, tint: item.tint)
        }
        WidgetSnapshot(timers: entries, updated: now).save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

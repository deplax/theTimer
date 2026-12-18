import AppIntents
import SwiftUI
import WidgetKit

@main
struct TheTimerWidgets: WidgetBundle {
    var body: some Widget {
        TimerWidget()
        ToggleTimerControl()
        NewTimerControl()
    }
}

// MARK: - Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: WidgetSnapshot(timers: [
            .init(id: UUID(), name: "Focus", label: "25m", end: .now.addingTimeInterval(570), remaining: 570, total: 1500,
                  paused: false, finished: false, stopwatchStart: nil, elapsed: 0, isRest: false, tint: nil),
        ], updated: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : SnapshotEntry(date: .now, snapshot: .load()))
    }

    /// 앱이 상태가 바뀔 때마다 다시 그리게 하므로, 다음 끝나는 시각에만 한 번 더 그린다.
    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snapshot = WidgetSnapshot.load()
        let next = snapshot.timers.compactMap(\.end).filter { $0 > .now }.min()
        completion(Timeline(entries: [SnapshotEntry(date: .now, snapshot: snapshot)],
                            policy: next.map { .after($0) } ?? .never))
    }
}

// MARK: - Widget

struct TimerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TheTimerWidget", provider: SnapshotProvider()) { entry in
            TimerWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "thetimer://show"))
        }
        .configurationDisplayName("Timers")
        .description("Your running timers.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TimerWidgetView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let timers = entry.snapshot.timers
        if WidgetSnapshot.groupID == nil {
            Text("Requires a signed build of The Timer.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        } else if timers.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "timer").font(.title)
                Text("No timers").font(.caption).foregroundStyle(.secondary)
            }
        } else if family == .systemSmall, let first = timers.first {
            VStack(alignment: .leading, spacing: 6) {
                Text(first.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                TimeText(timer: first).font(.system(size: 34, weight: .light).monospacedDigit())
                    .minimumScaleFactor(0.5)
                Progress(timer: first)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(timers.prefix(3)) { timer in
                    HStack {
                        Text(timer.title).lineLimit(1)
                        Spacer()
                        TimeText(timer: timer).monospacedDigit().font(.title3.weight(.light))
                    }
                    Progress(timer: timer)
                }
            }
        }
    }
}

/// 위젯이 스스로 1초마다 바꾸는 숫자
private struct TimeText: View {
    let timer: WidgetSnapshot.Entry

    var body: some View {
        if let end = timer.end, end > .now, !timer.paused {
            Text(timerInterval: Date.now...end, countsDown: true)
        } else if let start = timer.stopwatchStart {
            Text(timerInterval: start...Date.distantFuture, countsDown: false)
        } else if timer.finished {
            Text("Done")
        } else {
            Text(Duration.seconds(timer.paused ? timer.remaining : timer.elapsed),
                 format: .time(pattern: timer.remaining >= 3600 ? .hourMinuteSecond : .minuteSecond))
                .foregroundStyle(.secondary)
        }
    }
}

private struct Progress: View {
    let timer: WidgetSnapshot.Entry

    var body: some View {
        let tint: Color = timer.isRest ? .teal : .primary
        if let end = timer.end, end > .now, !timer.paused, timer.total > 0 {
            ProgressView(timerInterval: end.addingTimeInterval(-timer.total)...end, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(tint)
        } else if timer.total > 0 && timer.stopwatchStart == nil {
            ProgressView(value: timer.finished ? 0 : timer.remaining / timer.total).tint(tint)
        }
    }
}

// MARK: - Controls (제어 센터·메뉴바)

struct ToggleTimerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "TheTimerToggle") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "thetimer://toggle")!)) {
                Label("Pause or Resume", systemImage: "playpause")
            }
        }
        .displayName("Pause or Resume Timer")
    }
}

struct NewTimerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "TheTimerNew") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "thetimer://new")!)) {
                Label("New Timer", systemImage: "timer")
            }
        }
        .displayName("New Timer")
    }
}

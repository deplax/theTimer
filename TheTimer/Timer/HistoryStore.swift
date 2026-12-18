import Foundation
import Observation

struct HistoryEntry: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case timer, plan, stopwatch }
    var id = UUID()
    var name: String?
    var canonical: String
    var kind: Kind
    var start: Date
    var end: Date
    /// 멈춰 있던 시간을 뺀 실제 시간
    var duration: TimeInterval
    /// 끝까지 갔는지(중간에 멈추면 false)
    var completed: Bool
}

/// 쓴 타이머의 기록. 앱 컨테이너의 Application Support/history.json에 둔다.
@Observable
final class HistoryStore {
    private(set) var entries: [HistoryEntry] = []
    @ObservationIgnored private let url: URL?
    private static let limit = 5000

    init() {
        if AppDefaults.isSnapshotMode {
            url = nil
            return
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appendingPathComponent("history.json")
        if let url, let data = try? Data(contentsOf: url) {
            entries = (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
        }
    }

    func add(_ entry: HistoryEntry) {
        entries.append(entry)
        if entries.count > Self.limit { entries.removeFirst(entries.count - Self.limit) }
        save()
    }

    func clear() {
        entries = []
        save()
    }

    private func save() {
        guard let url, let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// 날짜별 합계(최근 `days`일, 오늘 포함)
    func dailyTotals(days: Int, calendar: Calendar = .current, now: Date = .now) -> [(day: Date, seconds: TimeInterval)] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: today)!
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            let total = entries.filter { $0.end >= day && $0.end < next }.reduce(0) { $0 + $1.duration }
            return (day, total)
        }
    }

    func total(since date: Date) -> TimeInterval {
        entries.filter { $0.end >= date }.reduce(0) { $0 + $1.duration }
    }

    func csv() -> String {
        let iso = ISO8601DateFormatter()
        func field(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["name,input,kind,start,end,duration_seconds,completed"]
        for e in entries {
            lines.append([field(e.name ?? ""), field(e.canonical), e.kind.rawValue, iso.string(from: e.start),
                          iso.string(from: e.end), String(Int(e.duration)), e.completed ? "true" : "false"]
                .joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

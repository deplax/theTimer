import Charts
import SwiftUI
import UniformTypeIdentifiers

/// 기록: 오늘·이번 주 합계, 최근 14일 막대, 최근 기록 목록, CSV 내보내기.
struct StatsView: View {
    let history: HistoryStore
    @State private var exporting = false
    @State private var confirmClear = false

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let week = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? today
        let days = history.dailyTotals(days: 14)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 24) {
                stat("Today", history.total(since: today))
                stat("This Week", history.total(since: week))
                stat("Sessions", nil, count: history.entries.filter { $0.end >= week }.count)
                Spacer()
            }
            Chart(days, id: \.day) { entry in
                BarMark(x: .value("Day", entry.day, unit: .day), y: .value("Minutes", entry.seconds / 60))
                    .foregroundStyle(calendar.isDateInToday(entry.day) ? AnyShapeStyle(.tint) : AnyShapeStyle(.tint.opacity(0.45)))
                    .cornerRadius(3)
            }
            .chartYAxisLabel(String(localized: "Minutes"))
            .chartXAxis { AxisMarks(values: .stride(by: .day, count: 2)) { _ in AxisValueLabel(format: .dateTime.day()) } }
            .frame(height: 160)
            .accessibilityLabel(Text("Minutes per day for the last 14 days"))

            List(history.entries.suffix(200).reversed()) { entry in
                HStack {
                    Image(systemName: entry.kind == .stopwatch ? "stopwatch" : entry.kind == .plan ? "repeat" : "timer")
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                    VStack(alignment: .leading) {
                        Text(entry.name ?? entry.canonical).lineLimit(1)
                        Text(entry.end, format: .dateTime.month().day().hour().minute())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Duration.seconds(entry.duration), format: .units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))
                        .monospacedDigit()
                    if !entry.completed {
                        Image(systemName: "stop.circle").foregroundStyle(.tertiary).help(Text("Stopped early"))
                    }
                }
            }
            .listStyle(.inset)
            .overlay {
                if history.entries.isEmpty {
                    ContentUnavailableView("No History Yet", systemImage: "chart.bar",
                                           description: Text("Finished timers show up here."))
                }
            }

            HStack {
                Button("Clear History…", role: .destructive) { confirmClear = true }
                    .disabled(history.entries.isEmpty)
                Spacer()
                Button("Export CSV…") { exporting = true }
                    .disabled(history.entries.isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 460, minHeight: 480)
        .fileExporter(isPresented: $exporting, document: CSVDocument(text: history.csv()), contentType: .commaSeparatedText,
                      defaultFilename: "TheTimer History") { _ in }
        .confirmationDialog("Clear all history?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { history.clear() }
        }
    }

    private func stat(_ title: LocalizedStringKey, _ seconds: TimeInterval?, count: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Group {
                if let seconds {
                    Text(Duration.seconds(seconds), format: .units(allowed: [.hours, .minutes], width: .abbreviated))
                } else {
                    Text("\(count ?? 0)")
                }
            }
            .font(.system(size: 26, weight: .light).monospacedDigit())
        }
    }
}

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String

    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

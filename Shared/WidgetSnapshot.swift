import Foundation

/// 앱이 위젯에 넘기는 타이머 목록. 앱 그룹 컨테이너의 widget.json.
/// 위젯은 끝나는 시각만 알면 스스로 초를 센다(Text(timerInterval:)), 앱이 1초마다 쓸 필요가 없다.
struct WidgetSnapshot: Codable {
    struct Entry: Codable, Identifiable, Hashable {
        var id: UUID
        var name: String?
        /// 이름이 없을 때 보일 표기(25m 등)
        var label: String
        /// 실행 중인 카운트다운의 끝
        var end: Date?
        /// 일시정지·끝났을 때 고정해서 보일 남은 시간
        var remaining: TimeInterval
        var total: TimeInterval
        var paused: Bool
        var finished: Bool
        /// 실행 중인 스톱워치의 시작
        var stopwatchStart: Date?
        var elapsed: TimeInterval
        var isRest: Bool
        var tint: String?

        var title: String { name ?? label }
    }

    var timers: [Entry]
    var updated: Date

    static let empty = WidgetSnapshot(timers: [], updated: .distantPast)

    /// 팀 ID가 붙은 앱 그룹(정식 서명 빌드)에서만 쓴다. 임시 서명 빌드에서 그룹 폴더를 열면 macOS가 권한 창을 띄운다.
    static var groupID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "TheTimerAppGroup") as? String,
              !id.isEmpty, !id.hasPrefix("com."), !id.hasPrefix("$") else { return nil }
        return id
    }

    static var fileURL: URL? {
        groupID.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }?
            .appendingPathComponent("widget.json")
    }

    static func load() -> WidgetSnapshot {
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return .empty }
        return snapshot
    }

    func save() {
        guard let url = Self.fileURL, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

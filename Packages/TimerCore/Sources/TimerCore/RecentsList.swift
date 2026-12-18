import Foundation

/// 최근에 쓴 타이머와 즐겨찾기. 둘 다 `ParsedInput.canonical` 문자열로 저장한다.
public struct RecentsList: Codable, Equatable, Sendable {
    public private(set) var recents: [String]
    public private(set) var favorites: [String]
    public var recentLimit: Int

    public init(recents: [String] = [], favorites: [String] = [], recentLimit: Int = 5) {
        self.recents = recents
        self.favorites = favorites
        self.recentLimit = recentLimit
    }

    public mutating func record(_ canonical: String) {
        guard !canonical.isEmpty else { return }
        recents.removeAll { $0 == canonical }
        recents.insert(canonical, at: 0)
        if recents.count > recentLimit { recents.removeLast(recents.count - recentLimit) }
    }

    public func isFavorite(_ canonical: String) -> Bool { favorites.contains(canonical) }

    public mutating func toggleFavorite(_ canonical: String) {
        if let i = favorites.firstIndex(of: canonical) {
            favorites.remove(at: i)
        } else {
            favorites.append(canonical)
        }
    }

    public mutating func removeRecent(_ canonical: String) {
        recents.removeAll { $0 == canonical }
    }

    /// 입력창 아래에 보일 목록: 즐겨찾기 먼저, 그 다음 즐겨찾기에 없는 최근 항목.
    public var suggestions: [String] {
        favorites + recents.filter { !favorites.contains($0) }
    }
}

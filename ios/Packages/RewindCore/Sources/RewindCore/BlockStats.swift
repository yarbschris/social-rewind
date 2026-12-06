import Foundation

/// What a blocked visit was to, for "Kept out". A fixed native list: the engine's `reason` is
/// untrusted (the page can post to the bridge) and comes from a downloadable rule pack, so it is
/// only ever matched against this list, never stored as is.
public enum BlockCategory: String, CaseIterable, Codable, Sendable {
    case reels, searchPosts, stories, comments, suggestedAccounts

    /// The rule pack feature whose routes count toward it.
    public var featureId: String {
        switch self {
        case .reels: "blockReels"
        case .searchPosts: "blockExplore"
        case .stories: "hideStories"
        case .comments: "hideComments"
        case .suggestedAccounts: "hideSuggestedAccounts"
        }
    }

    /// From a `routeBlocked` reason, `"<featureId>.route<n>"` (or `…:unsafe-target`). Mode locks
    /// (`"mode:…"`, leaving *DMs only*) and anything unknown give nil: they aren't counted.
    public init?(reason: String) {
        let prefix = reason.prefix { $0 != "." && $0 != ":" }
        guard reason.dropFirst(prefix.count).hasPrefix("."),
              let match = Self.allCases.first(where: { $0.featureId == prefix }) else { return nil }
        self = match
    }
}

/// Blocked visits per day and category. On-device only.
public struct BlockStats: Codable, Sendable, Equatable {
    /// `ViewStats.dayKey` → `BlockCategory` rawValue → count. Keyed by string so that a category
    /// a later build drops still decodes.
    public private(set) var days: [String: [String: Int]] = [:]

    public init() {}

    public mutating func record(_ category: BlockCategory, at date: Date = .now, calendar: Calendar = .current) {
        days[ViewStats.dayKey(for: date, calendar: calendar), default: [:]][category.rawValue, default: 0] += 1
    }

    /// Per category, over the `days` days ending today.
    public func counts(days count: Int, now: Date = .now, calendar: Calendar = .current) -> [BlockCategory: Int] {
        let today = calendar.startOfDay(for: now)
        var result: [BlockCategory: Int] = [:]
        for offset in 0..<max(count, 0) {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today),
                  let day = days[ViewStats.dayKey(for: date, calendar: calendar)] else { continue }
            for category in BlockCategory.allCases { result[category, default: 0] += day[category.rawValue] ?? 0 }
        }
        return result
    }

    public mutating func prune(keepingDays: Int = 60, now: Date = .now, calendar: Calendar = .current) {
        guard let cutoff = calendar.date(byAdding: .day, value: -keepingDays, to: now) else { return }
        let cutoffKey = ViewStats.dayKey(for: cutoff, calendar: calendar)
        days = days.filter { $0.key >= cutoffKey }
    }
}

/// One tap can be reported twice (the link tap, then the site's own navigation to the same page),
/// so the same path within a few seconds counts once.
public struct BlockDeduper: Sendable {
    public var window: TimeInterval
    private var last: (path: String, at: Date)?

    public init(window: TimeInterval = 3) { self.window = window }

    /// True if this is a new block to count.
    public mutating func isNew(path: String, at date: Date = .now) -> Bool {
        defer { last = (path, date) }
        guard let last, last.path == path else { return true }
        return date.timeIntervalSince(last.at) >= window
    }
}

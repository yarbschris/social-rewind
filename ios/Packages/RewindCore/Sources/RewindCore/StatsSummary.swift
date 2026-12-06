import Foundation

/// One number per day and platform, for `StatsSummary`: posts viewed, or minutes in a browser.
public struct DailySeries: Sendable, Equatable {
    /// `ViewStats.dayKey` → platform rawValue → value.
    public var days: [String: [String: Int]]
    /// Per day, 24 hourly counts (posts only; empty for minutes).
    public var hourly: [String: [Int]]
    /// The first day with any record: where history starts.
    public var firstDayKey: String?

    public init(days: [String: [String: Int]], hourly: [String: [Int]] = [:], firstDayKey: String? = nil) {
        self.days = days
        self.hourly = hourly
        self.firstDayKey = firstDayKey ?? days.keys.min()
    }

    /// Posts viewed.
    public init(posts stats: ViewStats) {
        self.init(days: stats.days.mapValues(\.counts), hourly: stats.days.mapValues(\.hourly), firstDayKey: stats.firstDayKey)
    }

    /// Whole minutes in a browser (or post mode), rounded down per platform.
    public init(minutes usage: BrowserUsage) {
        self.init(days: usage.days.mapValues { $0.mapValues { Int($0 / 60) } }, firstDayKey: usage.days.keys.min())
    }

    func total(_ key: String) -> Int? { days[key]?.values.reduce(0, +) }
}

/// The Stats tab's numbers for a week or a month ending today: posts viewed, or minutes.
///
/// "History" starts on the first day anything was recorded. Days before it aren't counted at all:
/// they'd only drag the average down. Today is shown but left out of the average, the streak and
/// the lightest/heaviest days, since it isn't over yet.
public struct StatsSummary: Equatable, Sendable {
    public enum Range: Int, CaseIterable, Sendable {
        case week = 7
        case month = 30
    }

    public struct Day: Equatable, Sendable {
        public var date: Date
        public var count: Int
        /// On or after the first recorded day.
        public var hasHistory: Bool
    }

    /// Oldest first; the last one is today.
    public var days: [Day]
    public var today: Int
    /// Mean of the range's finished days with history. nil before there's any.
    public var average: Double?
    /// Every day in the range, today included.
    public var total: Int
    /// The same total for the range before, only when every day of it has history (a half-empty
    /// previous week would make any change look huge).
    public var previousTotal: Int?
    /// Mean of the finished days with history in this range, for comparing like with like.
    var finishedAverage: Double?
    /// Finished days with history that came in under the average, out of `daysCounted`.
    public var daysUnderAverage: Int
    public var daysCounted: Int
    /// Finished days in a row, back from yesterday, under the average.
    public var streak: Int
    public var lightest: Day?
    public var heaviest: Day?
    /// Start hour (0–23) of the busiest two hours across the range. nil without hourly counts.
    public var busiestHour: Int?
    /// Per platform rawValue, every day in the range.
    public var byPlatform: [String: Int]

    public init(stats: ViewStats, range: Range, now: Date = .now, calendar: Calendar = .current) {
        self.init(series: DailySeries(posts: stats), range: range, now: now, calendar: calendar)
    }

    public init(series: DailySeries, range: Range, now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let first = series.firstDayKey
        func day(_ offset: Int) -> Day {
            let date = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let key = ViewStats.dayKey(for: date, calendar: calendar)
            return Day(date: date, count: series.total(key) ?? 0, hasHistory: first.map { key >= $0 } ?? false)
        }
        let n = range.rawValue
        days = (0..<n).reversed().map(day)
        self.today = days.last?.count ?? 0
        total = days.reduce(0) { $0 + $1.count }

        let previous = (n..<(2 * n)).map(day)
        previousTotal = previous.allSatisfy(\.hasHistory) ? previous.reduce(0) { $0 + $1.count } : nil

        let finished = days.dropLast().filter(\.hasHistory)
        daysCounted = finished.count
        average = finished.isEmpty ? nil : Double(finished.reduce(0) { $0 + $1.count }) / Double(finished.count)
        finishedAverage = average
        if let average {
            daysUnderAverage = finished.filter { Double($0.count) < average }.count
            streak = finished.reversed().prefix { Double($0.count) < average }.count
        } else {
            daysUnderAverage = 0
            streak = 0
        }
        lightest = finished.min { $0.count < $1.count }
        heaviest = finished.max { $0.count < $1.count }

        var hours = Array(repeating: 0, count: 24)
        var platforms: [String: Int] = [:]
        for d in days {
            let key = ViewStats.dayKey(for: d.date, calendar: calendar)
            for (i, n) in (series.hourly[key] ?? []).prefix(24).enumerated() { hours[i] += n }
            for (p, n) in series.days[key] ?? [:] { platforms[p, default: 0] += n }
        }
        byPlatform = platforms
        let windows: [Int] = (0..<24).map { hour in hours[hour] + hours[(hour + 1) % 24] }
        if let best = windows.max(), best > 0 {
            busiestHour = windows.firstIndex(of: best)
        } else {
            busiestHour = nil
        }
    }

    /// Percent change in posts per day: this range's finished days against the whole previous range.
    /// Today is left out, since a half-finished day would read as a drop. nil without a full
    /// previous range or a finished day in this one.
    public var changePercent: Int? {
        guard let previousTotal, previousTotal > 0, let current = finishedAverage else { return nil }
        let before = Double(previousTotal) / Double(days.count)
        return Int(((current - before) / before * 100).rounded())
    }

    /// Today against the average: negative is fewer. nil without an average.
    public var todayVersusAverage: Int? {
        average.map { today - Int($0.rounded()) }
    }
}

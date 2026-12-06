import Charts
import RewindCore
import SwiftUI

/// What the Today card, the tiles and the daily chart measure.
enum StatsMetric: String {
    case posts, minutes
}

/// Posts viewed and time spent over a week or a month, from on-device records only.
struct StatsView: View {
    @Environment(AppModel.self) private var model
    @State private var range: StatsSummary.Range = .week
    @AppStorage("stats.metric") private var metric: StatsMetric = .posts

    var body: some View {
        let summary = metric == .posts
            ? StatsSummary(stats: model.stats, range: range)
            : StatsSummary(series: DailySeries(minutes: model.browserUsage), range: range)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                ScreenTitle(title: "Stats")
                SegmentedPicker(options: [("Week", StatsSummary.Range.week), ("Month", .month)], selection: $range)
                    .fixedSize()
            }

            SegmentedPicker(options: [("Posts viewed", StatsMetric.posts), ("Time spent", .minutes)],
                            selection: $metric, fills: true)

            TodayVersusAverage(summary: summary, metric: metric, aside: aside)

            HStack(alignment: .top, spacing: 12) {
                Tile(title: range == .week ? "This week" : "Last 30 days", value: Self.amount(summary.total, metric)) {
                    ChangeLine(percent: summary.changePercent, range: range)
                }
                Tile(title: "Days under average",
                     value: summary.average == nil ? "–" : "\(summary.daysUnderAverage) of \(summary.daysCounted)") {
                    Text(summary.average == nil ? "Needs a full day first" : "Streak: \(summary.streak) \(summary.streak == 1 ? "day" : "days")")
                        .font(AppFont.caption).foregroundStyle(Palette.secondary)
                }
            }

            PerDayChart(summary: summary, range: range, metric: metric)

            WhenYouScroll(map: WeekdayHeatmap(stats: model.stats))

            KeptOut(range: range)

            if BuildFeatures.screenTime {
                PostModeCard(range: range)
            }

            ByPlatform(summary: summary, metric: metric)

            Text("Counts and times stay on this iPhone and are never uploaded. A post counts once a day, after it's been at least half on screen for a second.")
                .font(AppFont.caption)
                .foregroundStyle(Palette.secondary)
                .lineSpacing(3)
        }
        .screenScroll(spacing: 16)
    }

    /// The Today card's last line: the other measure for today, and the pace.
    private var aside: String? {
        let platforms = Platform.allCases.filter(\.isAvailable)
        let posts = platforms.reduce(0) { $0 + model.stats.count(platform: $1) }
        let minutes = Int(platforms.reduce(0) { $0 + model.usedToday($1) } / 60)
        guard minutes > 0 else { return nil }
        let pace = posts > 0 ? Double(posts) / Double(minutes) : nil
        let paceText = pace.map { $0.formatted(.number.precision(.fractionLength(0...1))) }
        switch metric {
        case .posts:
            return ["Over \(minutes) min of scrolling", paceText.map { "about \($0) posts a minute" }]
                .compactMap { $0 }.joined(separator: " · ")
        case .minutes:
            guard let paceText else { return "No posts counted in that time" }
            return "\(posts) \(posts == 1 ? "post" : "posts") seen in that time · about \(paceText) a minute"
        }
    }

    /// "320", or "3 h 28 min" for minutes.
    static func amount(_ value: Int, _ metric: StatsMetric) -> String {
        guard metric == .minutes else { return value.formatted() }
        return minutes(value)
    }

    static func minutes(_ value: Int) -> String {
        value < 60 ? "\(value) min" : value % 60 == 0 ? "\(value / 60) h" : "\(value / 60) h \(value % 60) min"
    }

    /// "9–11 PM" for a two-hour window starting at `hour`.
    static func hours(from hour: Int) -> String {
        let calendar = Calendar.current
        let start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        let end = start.addingTimeInterval(2 * 3600)
        return "\(start.formatted(.dateTime.hour()))–\(end.formatted(.dateTime.hour()))"
    }
}

/// Dark card: today's number, how it compares, and a bar against the daily average.
private struct TodayVersusAverage: View {
    let summary: StatsSummary
    let metric: StatsMetric
    let aside: String?

    var body: some View {
        let unit = metric == .posts ? "posts" : "min"
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today").font(AppFont.caption).foregroundStyle(Palette.Hero.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(summary.today)").font(AppFont.number(48)).foregroundStyle(Palette.Hero.text)
                        Text(unit).font(AppFont.text(17, .medium)).foregroundStyle(Palette.Hero.secondary)
                    }
                }
                Spacer(minLength: 8)
                if let difference = summary.todayVersusAverage {
                    let under = difference <= 0
                    let amount = metric == .posts ? "\(abs(difference))" : "\(abs(difference)) min"
                    Text(under ? "\(amount) under average" : "\(amount) over average")
                        .font(AppFont.text(13, .semibold, relativeTo: .footnote))
                        .foregroundStyle(under ? Palette.Hero.good : Palette.Hero.over)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(under ? Palette.Hero.goodBackground : Palette.Hero.overBackground, in: Capsule())
                }
            }
            if let average = summary.average {
                AverageBar(today: Double(summary.today), average: average)
                HStack {
                    Text("0")
                    Spacer()
                    Text("Your daily average: \(Int(average.rounded()))\(metric == .minutes ? " min" : "")")
                }
                .font(AppFont.text(12, relativeTo: .caption))
                .foregroundStyle(Palette.Hero.tertiary)
            } else {
                Text("Your daily average shows after your first full day.")
                    .font(AppFont.caption).foregroundStyle(Palette.Hero.tertiary)
            }
            if let aside {
                Rectangle().fill(Palette.Hero.track).frame(height: 1)
                Text(aside).font(AppFont.caption).foregroundStyle(Palette.Hero.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.Hero.background, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Today's progress toward (or past) the average, with a white marker at the average.
private struct AverageBar: View {
    let today: Double
    let average: Double

    var body: some View {
        GeometryReader { geo in
            let scale = max(average, today, 1)
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.Hero.track)
                Capsule().fill(Color.accentColor).frame(width: max(8, width * today / scale))
                Rectangle()
                    .fill(Palette.Hero.text)
                    .frame(width: 2, height: 16)
                    .offset(x: min(width * average / scale, width) - 2)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// A small white tile: a label, a big number and a line under it.
private struct Tile<Footer: View>: View {
    let title: String
    let value: String
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(AppFont.caption).foregroundStyle(Palette.secondary)
            Text(value).font(AppFont.number(28)).foregroundStyle(Palette.ink).minimumScaleFactor(0.6).lineLimit(1)
            footer
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// "↓ 12% vs last week": down is good.
private struct ChangeLine: View {
    let percent: Int?
    let range: StatsSummary.Range

    var body: some View {
        if let percent {
            let down = percent <= 0
            HStack(spacing: 4) {
                Image(systemName: down ? "arrow.down" : "arrow.up").font(.system(size: 11, weight: .heavy))
                Text("\(abs(percent))% vs \(range == .week ? "last week" : "prior 30")")
            }
            .font(AppFont.text(13, .semibold, relativeTo: .footnote))
            .foregroundStyle(down ? Palette.success : Palette.warning)
        } else {
            Text(range == .week ? "No earlier week yet" : "No earlier month yet")
                .font(AppFont.caption).foregroundStyle(Palette.secondary)
        }
    }
}

/// One bar per day, a dashed line at the average; today in the accent colour, days above the
/// average darker than days below. Lightest and heaviest days underneath.
private struct PerDayChart: View {
    let summary: StatsSummary
    let range: StatsSummary.Range
    let metric: StatsMetric

    var body: some View {
        let unit = metric == .posts ? "posts" : "minutes"
        Card(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(metric == .posts ? "Posts per day" : "Minutes per day").font(AppFont.bodySemibold).foregroundStyle(Palette.ink)
                Spacer()
                if summary.average != nil {
                    LegendLine(color: Palette.averageLine, label: "Average")
                }
            }
            Chart {
                ForEach(Array(summary.days.enumerated()), id: \.offset) { index, day in
                    BarMark(x: .value("Day", day.date, unit: .day), y: .value(unit, day.count))
                        .foregroundStyle(color(for: day, isToday: index == summary.days.count - 1))
                        .clipShape(RoundedRectangle(cornerRadius: range == .week ? 6 : 3, style: .continuous))
                        .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).month().day()))
                        .accessibilityValue("\(day.count) \(unit)")
                }
                if let average = summary.average {
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(Palette.averageLine)
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .accessibilityLabel("Average")
                        .accessibilityValue("\(Int(average.rounded())) \(unit)")
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis { dayAxis(range) }
            .frame(height: 140)

            if summary.lightest != nil {
                RowDivider()
                HStack(alignment: .top) {
                    Extreme(title: "Lightest", day: summary.lightest)
                    Extreme(title: "Heaviest", day: summary.heaviest)
                }
            }
        }
    }

    private func color(for day: StatsSummary.Day, isToday: Bool) -> Color {
        if isToday { return .accentColor }
        guard let average = summary.average else { return Palette.barBelow }
        return Double(day.count) > average ? Palette.barAbove : Palette.barBelow
    }

    private func Extreme(title: String, day: StatsSummary.Day?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(AppFont.text(12, relativeTo: .caption)).foregroundStyle(Palette.secondary)
            Text(day.map(text) ?? "–").font(AppFont.text(14, .semibold)).foregroundStyle(Palette.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func text(_ day: StatsSummary.Day) -> String {
        let name = range == .week
            ? day.date.formatted(.dateTime.weekday(.abbreviated))
            : day.date.formatted(.dateTime.month(.abbreviated).day())
        return "\(name) · \(StatsView.amount(day.count, metric))"
    }
}

/// Weekday labels every day for a week, every ten days for a month.
@AxisContentBuilder
private func dayAxis(_ range: StatsSummary.Range) -> some AxisContent {
    AxisMarks(values: .stride(by: .day, count: range == .week ? 1 : 10)) { _ in
        AxisValueLabel(format: range == .week
                       ? .dateTime.weekday(.abbreviated)
                       : .dateTime.month(.abbreviated).day())
            .font(AppFont.text(12, relativeTo: .caption))
            .foregroundStyle(Palette.secondary)
    }
}

/// A short dashed line and its label, for chart legends.
private struct LegendLine: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Rectangle()
                .fill(.clear)
                .frame(width: 14, height: 2)
                .overlay(Rectangle().stroke(color, style: StrokeStyle(lineWidth: 2, dash: [3, 2])))
            Text(label)
        }
        .font(AppFont.text(12, relativeTo: .caption))
        .foregroundStyle(Palette.secondary)
    }
}

/// Posts by weekday and two-hour slot over the last four weeks.
private struct WhenYouScroll: View {
    let map: WeekdayHeatmap

    var body: some View {
        Card(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("When you scroll").font(AppFont.bodySemibold).foregroundStyle(Palette.ink)
                Text(map.isReady ? "Posts by weekday and time, last 4 weeks"
                                 : "Shows once you have a week of history: \(map.daysOfHistory) of \(WeekdayHeatmap.neededDays) days so far.")
                    .font(AppFont.caption).foregroundStyle(Palette.secondary)
            }
            if map.isReady {
                grid
                if let busiest = map.busiest {
                    RowDivider()
                    HStack {
                        Text("Busiest").font(AppFont.text(14)).foregroundStyle(Palette.secondary)
                        Spacer()
                        Text(Self.describe(busiest)).font(AppFont.text(14, .semibold)).foregroundStyle(Palette.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.hairline)
                        Capsule().fill(Color.accentColor)
                            .frame(width: max(6, geo.size.width * CGFloat(map.daysOfHistory) / CGFloat(WeekdayHeatmap.neededDays)))
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)
            }
        }
    }

    private var grid: some View {
        let symbols = Calendar.current.shortWeekdaySymbols
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(map.rows, id: \.weekday) { row in
                HStack(spacing: 4) {
                    Text(symbols[row.weekday - 1])
                        .font(AppFont.text(11, relativeTo: .caption2))
                        .foregroundStyle(Palette.secondary)
                        .frame(width: 32, alignment: .leading)
                    ForEach(Array(row.slots.enumerated()), id: \.offset) { _, count in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(shade(map.level(count)))
                            .frame(maxWidth: .infinity)
                            .frame(height: 20)
                    }
                }
            }
            HStack(spacing: 0) {
                let labels = ["12a", "6a", "12p", "6p", "12a"]
                ForEach(labels.indices, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    Text(labels[i])
                }
            }
            .font(AppFont.text(11, relativeTo: .caption2))
            .foregroundStyle(Palette.secondary)
            .padding(.leading, 36)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Posts by weekday and time of day")
        .accessibilityValue(map.busiest.map { "Busiest: \(Self.describe($0))" } ?? "No posts yet")
    }

    private func shade(_ level: Int) -> Color {
        switch level {
        case 0: Palette.hairline
        case 1: Color.accentColor.opacity(0.18)
        case 2: Color.accentColor.opacity(0.38)
        case 3: Color.accentColor.opacity(0.62)
        default: Color.accentColor.opacity(0.92)
        }
    }

    /// "Sundays, 9–11 PM".
    static func describe(_ cell: WeekdayHeatmap.Cell) -> String {
        "\(Calendar.current.weekdaySymbols[cell.weekday - 1])s, \(StatsView.hours(from: cell.startHour))"
    }
}

/// "Kept out": blocked visits per category, one tile each for blocks that are on (or that
/// counted something in the range).
private struct KeptOut: View {
    @Environment(AppModel.self) private var model
    let range: StatsSummary.Range

    var body: some View {
        let counts = model.blockStats.counts(days: range.rawValue)
        let platforms = Platform.allCases.filter(\.isAvailable)
        let shown = BlockCategory.allCases.filter { category in
            (counts[category] ?? 0) > 0 || platforms.contains { model.isFeatureOn(category.featureId, for: $0) }
        }
        let total = shown.reduce(0) { $0 + (counts[$1] ?? 0) }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(range == .week ? "Kept out this week" : "Kept out, last 30 days").font(AppFont.sectionLabel)
                    Spacer()
                    Text("\(total) \(total == 1 ? "time" : "times")").font(AppFont.caption)
                }
                .foregroundStyle(Palette.secondary)
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(shown, id: \.self) { category in
                        KeptOutTile(category: category, count: counts[category] ?? 0)
                    }
                }

                Text("Each time a link or page you've blocked didn't open. Only blocks you have on show here.")
                    .font(AppFont.caption).foregroundStyle(Palette.secondary).lineSpacing(3)
                    .padding(.horizontal, 4)
            }
        }
    }
}

private struct KeptOutTile: View {
    let category: BlockCategory
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: Self.symbol(category))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 32)
                .background(Palette.iconTile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            Text("\(count)").font(AppFont.number(28)).foregroundStyle(Palette.ink)
            Text(Self.label(category)).font(AppFont.caption).foregroundStyle(Palette.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    static func symbol(_ category: BlockCategory) -> String {
        switch category {
        case .reels: "play.rectangle"
        case .searchPosts: "magnifyingglass"
        case .stories: "circle.dashed"
        case .comments: "bubble.left"
        case .suggestedAccounts: "person.badge.plus"
        }
    }

    static func label(_ category: BlockCategory) -> String {
        switch category {
        case .reels: "Reels"
        case .searchPosts: "Search posts"
        case .stories: "Stories"
        case .comments: "Comments"
        case .suggestedAccounts: "Suggested accounts"
        }
    }
}

/// Minutes in the real app per day, against the daily allowance. Shown while post mode is on for
/// a platform, or when it was used in the range.
private struct PostModeCard: View {
    @Environment(AppModel.self) private var model
    let range: StatsSummary.Range

    var body: some View {
        let platforms = Platform.allCases.filter(\.isAvailable)
        let enabled = platforms.filter { model.screenTime(for: $0).postMode.enabled }
        let today = platforms.reduce(0) { $0 + model.postModeUsedToday($1) }
        let history = PostModeHistory(usage: model.postModeUsage, todaySeconds: today, range: range)
        let allowance = enabled.reduce(0) { $0 + model.screenTime(for: $1).postMode.dailyAllowanceMinutes }
        if !enabled.isEmpty || history.totalMinutes > 0 {
            Card(spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Post mode").font(AppFont.bodySemibold).foregroundStyle(Palette.ink)
                    Spacer()
                    if allowance > 0 { LegendLine(color: Palette.warning, label: "Daily allowance") }
                }
                HStack(spacing: 20) {
                    Figure(value: StatsView.minutes(history.totalMinutes), label: range == .week ? "this week" : "last 30 days")
                    Figure(value: "\(history.daysWithout) of \(history.days.count)", label: "days without it")
                }
                Chart {
                    ForEach(history.days, id: \.date) { day in
                        BarMark(x: .value("Day", day.date, unit: .day), y: .value("Minutes", day.minutes))
                            .foregroundStyle(day.date == history.days.last?.date ? Color.accentColor : Palette.barAbove)
                            .clipShape(RoundedRectangle(cornerRadius: range == .week ? 5 : 2, style: .continuous))
                            .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).month().day()))
                            .accessibilityValue("\(day.minutes) minutes")
                    }
                    if allowance > 0 {
                        RuleMark(y: .value("Allowance", allowance))
                            .foregroundStyle(Palette.warning)
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                            .accessibilityLabel("Daily allowance")
                            .accessibilityValue("\(allowance) minutes")
                    }
                }
                .chartYScale(domain: 0...max(Double(allowance) * 1.5, Double(history.days.map(\.minutes).max() ?? 0), 1))
                .chartYAxis(.hidden)
                .chartXAxis { dayAxis(range) }
                .frame(height: 90)
                Text(caption(enabled: enabled, allowance: allowance))
                    .font(AppFont.caption).foregroundStyle(Palette.secondary).lineSpacing(3)
            }
        }
    }

    private func caption(enabled: [Platform], allowance: Int) -> String {
        let app = enabled.count == 1 ? "the \(enabled[0].displayName) app" : "the apps themselves"
        let time = "Time in \(app), not Social Rewind."
        return allowance > 0 ? "Allowance: \(allowance) min a day. \(time)" : time
    }

    private func Figure(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(AppFont.number(24)).foregroundStyle(Palette.ink)
            Text(label).font(AppFont.text(12, relativeTo: .caption)).foregroundStyle(Palette.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One row and bar per platform for the range, plus today's minutes.
private struct ByPlatform: View {
    @Environment(AppModel.self) private var model
    let summary: StatsSummary
    let metric: StatsMetric

    var body: some View {
        let platforms = Platform.allCases.filter(\.isAvailable)
        let top = max(platforms.map { summary.byPlatform[$0.rawValue] ?? 0 }.max() ?? 0, 1)
        Card(spacing: 12) {
            Text("By platform").font(AppFont.bodySemibold).foregroundStyle(Palette.ink)
            ForEach(platforms) { platform in
                let count = summary.byPlatform[platform.rawValue] ?? 0
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(platform.displayName).font(AppFont.text(14))
                        Spacer()
                        Text(StatsView.amount(count, metric)).font(AppFont.text(14, .semibold))
                    }
                    .foregroundStyle(Palette.ink)
                    GeometryReader { geo in
                        Capsule().fill(Color.accentColor)
                            .frame(width: max(8, geo.size.width * CGFloat(count) / CGFloat(top)))
                    }
                    .frame(height: 8)
                    Text(minutesToday(platform)).font(AppFont.caption).foregroundStyle(Palette.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            Text("More platforms show here as they're added.").font(AppFont.caption).foregroundStyle(Palette.secondary)
        }
    }

    private func minutesToday(_ platform: Platform) -> String {
        var parts = ["Today: \(Int(model.usedToday(platform) / 60)) min here"]
        let post = Int(model.postModeUsedToday(platform) / 60)
        if BuildFeatures.screenTime && post > 0 { parts.append("\(post) min in post mode") }
        return parts.joined(separator: " · ")
    }
}

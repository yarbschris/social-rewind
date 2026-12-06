import Charts
import RewindCore
import SwiftUI

/// Posts viewed over a week or a month, from on-device counts only.
struct StatsView: View {
    @Environment(AppModel.self) private var model
    @State private var range: StatsSummary.Range = .week

    var body: some View {
        let summary = StatsSummary(stats: model.stats, range: range)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                ScreenTitle(title: "Stats")
                SegmentedPicker(options: [("Week", StatsSummary.Range.week), ("Month", .month)], selection: $range)
                    .fixedSize()
            }

            TodayVersusAverage(summary: summary)

            HStack(alignment: .top, spacing: 12) {
                Tile(title: range == .week ? "This week" : "Last 30 days", value: summary.total.formatted()) {
                    ChangeLine(percent: summary.changePercent, range: range)
                }
                Tile(title: "Days under average",
                     value: summary.average == nil ? "–" : "\(summary.daysUnderAverage) of \(summary.daysCounted)") {
                    Text(summary.average == nil ? "Needs a full day first" : "Streak: \(summary.streak) \(summary.streak == 1 ? "day" : "days")")
                        .font(AppFont.caption).foregroundStyle(Palette.secondary)
                }
            }

            PostsChart(summary: summary, range: range)

            SectionCard {
                ValueRow(title: "Lightest day", value: dayText(summary.lightest), valueColor: Palette.ink)
                RowDivider()
                ValueRow(title: "Heaviest day", value: dayText(summary.heaviest), valueColor: Palette.ink)
                // Hourly counts only exist for days recorded since they were added.
                if let hour = summary.busiestHour {
                    RowDivider()
                    ValueRow(title: "Busiest time", value: Self.hours(from: hour), valueColor: Palette.ink)
                }
            }

            ByPlatform(summary: summary)

            Text("Counts stay on this iPhone and are never uploaded. A post counts once a day, after it's been at least half on screen for a second.")
                .font(AppFont.caption)
                .foregroundStyle(Palette.secondary)
                .lineSpacing(3)
        }
        .screenScroll(spacing: 16)
    }

    private func dayText(_ day: StatsSummary.Day?) -> String {
        guard let day else { return "–" }
        let name = range == .week
            ? day.date.formatted(.dateTime.weekday(.abbreviated))
            : day.date.formatted(.dateTime.month(.abbreviated).day())
        return "\(name) · \(day.count)"
    }

    /// "9–11 PM" for a two-hour window starting at `hour`.
    static func hours(from hour: Int) -> String {
        let calendar = Calendar.current
        let start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        let end = start.addingTimeInterval(2 * 3600)
        return "\(start.formatted(.dateTime.hour()))–\(end.formatted(.dateTime.hour()))"
    }
}

/// Dark card: today's count, how it compares, and a bar against the daily average.
private struct TodayVersusAverage: View {
    let summary: StatsSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today").font(AppFont.caption).foregroundStyle(Palette.Hero.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(summary.today)").font(AppFont.number(48)).foregroundStyle(Palette.Hero.text)
                        Text("posts").font(AppFont.text(17, .medium)).foregroundStyle(Palette.Hero.secondary)
                    }
                }
                Spacer(minLength: 8)
                if let difference = summary.todayVersusAverage {
                    let under = difference <= 0
                    Text(under ? "\(-difference) under average" : "\(difference) over average")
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
                    Text("Your daily average: \(Int(average.rounded()))")
                }
                .font(AppFont.text(12, relativeTo: .caption))
                .foregroundStyle(Palette.Hero.tertiary)
            } else {
                Text("Your daily average shows after your first full day.")
                    .font(AppFont.caption).foregroundStyle(Palette.Hero.tertiary)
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
            Text(value).font(AppFont.number(28)).foregroundStyle(Palette.ink).minimumScaleFactor(0.7).lineLimit(1)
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
/// average darker than days below.
private struct PostsChart: View {
    let summary: StatsSummary
    let range: StatsSummary.Range

    var body: some View {
        Card(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Posts per day").font(AppFont.bodySemibold).foregroundStyle(Palette.ink)
                Spacer()
                if summary.average != nil {
                    HStack(spacing: 6) {
                        Rectangle()
                            .fill(.clear)
                            .frame(width: 14, height: 2)
                            .overlay(Rectangle().stroke(Palette.averageLine, style: StrokeStyle(lineWidth: 2, dash: [3, 2])))
                        Text("Average")
                    }
                    .font(AppFont.text(12, relativeTo: .caption))
                    .foregroundStyle(Palette.secondary)
                }
            }
            Chart {
                ForEach(Array(summary.days.enumerated()), id: \.offset) { index, day in
                    BarMark(x: .value("Day", day.date, unit: .day), y: .value("Posts", day.count))
                        .foregroundStyle(color(for: day, isToday: index == summary.days.count - 1))
                        .clipShape(RoundedRectangle(cornerRadius: range == .week ? 6 : 3, style: .continuous))
                        .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).month().day()))
                        .accessibilityValue("\(day.count) posts")
                }
                if let average = summary.average {
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(Palette.averageLine)
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .accessibilityLabel("Average")
                        .accessibilityValue("\(Int(average.rounded())) posts")
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: range == .week ? 1 : 10)) { _ in
                    AxisValueLabel(format: range == .week
                                   ? .dateTime.weekday(.abbreviated)
                                   : .dateTime.month(.abbreviated).day())
                        .font(AppFont.text(12, relativeTo: .caption))
                        .foregroundStyle(Palette.secondary)
                }
            }
            .frame(height: 140)
        }
    }

    private func color(for day: StatsSummary.Day, isToday: Bool) -> Color {
        if isToday { return .accentColor }
        guard let average = summary.average else { return Palette.barBelow }
        return Double(day.count) > average ? Palette.barAbove : Palette.barBelow
    }
}

/// One row and bar per platform for the range, plus today's minutes.
private struct ByPlatform: View {
    @Environment(AppModel.self) private var model
    let summary: StatsSummary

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
                        Text(count.formatted()).font(AppFont.text(14, .semibold))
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

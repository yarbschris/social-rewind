import RewindCore
import SwiftUI

/// Posts viewed, from on-device counts only.
struct StatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section("Today") {
                ForEach(Platform.allCases.filter(\.isAvailable)) { platform in
                    LabeledContent(platform.displayName, value: todaySummary(platform))
                }
            }

            Section("Last 7 days") {
                ForEach(lastSevenDays, id: \.self) { date in
                    LabeledContent(date.formatted(.dateTime.weekday(.wide).day().month()),
                                   value: "\(model.stats.total(on: date)) posts")
                }
            }

            Section {
                EmptyView()
            } footer: {
                Text("Counts stay on this iPhone and are never uploaded. A post counts once a day, after it's been at least half on screen for a second.")
            }
        }
        .navigationTitle("Stats")
    }

    /// Posts and minutes here, plus post-mode minutes in the real app when there were any.
    private func todaySummary(_ platform: Platform) -> String {
        var parts = ["\(model.stats.count(platform: platform)) posts", "\(Int(model.usedToday(platform) / 60)) min"]
        let post = Int(model.postModeUsedToday(platform) / 60)
        if BuildFeatures.screenTime && post > 0 { parts.append("\(post) min post mode") }
        return parts.joined(separator: " · ")
    }

    private var lastSevenDays: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) }
    }
}

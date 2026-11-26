import SwiftUI
import Charts

/// Progress charts: cards by stage and reviews per day, built with Swift Charts.
struct StatsView: View {
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let days = ReviewStats.reviewsPerDay(store.reviews)

        NavigationStack {
            List {
                Section("Cards by Stage") {
                    if store.cards.isEmpty {
                        Text("No cards yet. Make a deck to see your stages here.")
                            .foregroundStyle(.secondary)
                    } else {
                        StageChart(counts: Card.Stage.allCases.map { ($0, store.count($0)) })
                    }
                }

                Section("Reviews, Last 7 Days") {
                    ReviewsChart(days: days)
                }
            }
            .navigationTitle("Stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Bar chart with one bar per stage (New, Learning, Mastered).
struct StageChart: View {
    let counts: [(stage: Card.Stage, count: Int)]

    var body: some View {
        Chart(counts, id: \.stage) { item in
            BarMark(
                x: .value("Stage", item.stage.rawValue),
                y: .value("Cards", item.count)
            )
            .foregroundStyle(item.stage.color)
            .annotation(position: .top) {
                Text("\(item.count)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 180)
        .padding(.vertical, 8)
    }
}

/// Bar chart of reviews per day, with a weekly total above it.
struct ReviewsChart: View {
    let days: [DayCount]

    private var total: Int { days.map(\.count).reduce(0, +) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(total == 1 ? "1 review this week" : "\(total) reviews this week")
                .font(.headline)

            if total == 0 {
                Text("No reviews yet. Study some cards to see your progress here.")
                    .foregroundStyle(.secondary)
            } else {
                Chart(days) { day in
                    BarMark(
                        x: .value("Day", day.day, unit: .day),
                        y: .value("Reviews", day.count)
                    )
                    .foregroundStyle(Color.accentColor)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                    }
                }
                .frame(height: 180)
            }
        }
        .padding(.vertical, 8)
    }
}

extension Card.Stage {
    var color: Color {
        switch self {
        case .new: .blue
        case .learning: .orange
        case .mastered: .green
        }
    }
}

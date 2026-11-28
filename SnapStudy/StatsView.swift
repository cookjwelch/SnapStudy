import SwiftUI
import Charts

/// Progress charts: cards by stage and reviews per day, built with Swift Charts.
struct StatsView: View {
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        let days = ReviewStats.reviewsPerDay(store.reviews)

        NavigationStack {
            List {
                Section("Cards by Stage") {
                    if store.cards.isEmpty {
                        Text("No cards yet. Make a deck to see your stages here.")
                            .foregroundStyle(theme.textMuted)
                    } else {
                        StageChart(counts: Card.Stage.allCases.map { ($0, store.count($0)) })
                    }
                }
                .themedRow(.plain)

                Section("Reviews, Last 7 Days") {
                    ReviewsChart(days: days)
                }
                .themedRow(.plain)
            }
            .themedListBackground()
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
    /// Grows with Dynamic Type so the axis labels have room at large text sizes.
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 180
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.theme) private var theme

    var body: some View {
        // At the largest text sizes the stage names don't fit under vertical bars,
        // so the bars turn sideways and the names get their own rows.
        let horizontal = dynamicTypeSize.isAccessibilitySize

        Chart(counts, id: \.stage) { item in
            if horizontal {
                styled(BarMark(x: .value("Cards", item.count), y: .value("Stage", item.stage.rawValue)),
                       item: item, countPosition: .trailing)
            } else {
                styled(BarMark(x: .value("Stage", item.stage.rawValue), y: .value("Cards", item.count)),
                       item: item, countPosition: .top)
            }
        }
        .chartXAxis(horizontal ? .hidden : .automatic)
        .chartYAxis {
            // Stage names only (no grid lines through them) when the bars are sideways.
            if horizontal {
                AxisMarks { AxisValueLabel() }
            } else if !theme.isClassic {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(theme.accent.opacity(0.3))
                    AxisValueLabel()
                }
            }
        }
        .frame(height: chartHeight)
        .padding(.vertical, 8)
        // Rebuilt when the bars turn sideways, so changing the text size with this
        // screen open doesn't leave the chart with a stale layout (it crashed Charts).
        .id(horizontal)
    }

    /// Color, VoiceOver text and the count label shared by both bar directions.
    private func styled(_ bar: BarMark, item: (stage: Card.Stage, count: Int),
                        countPosition: AnnotationPosition) -> some ChartContent {
        bar
            .foregroundStyle(item.stage.color(theme))
            // VoiceOver reads each bar, e.g. "Learning, 2 cards".
            .accessibilityLabel(item.stage.rawValue)
            .accessibilityValue(item.count == 1 ? "1 card" : "\(item.count) cards")
            .annotation(position: countPosition) {
                Text("\(item.count)")
                    .font(theme.text(.caption, weight: .bold))
                    .foregroundStyle(theme.textSecondary)
            }
    }
}

/// Bar chart of reviews per day, with a weekly total above it.
struct ReviewsChart: View {
    let days: [DayCount]
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 180
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.theme) private var theme

    private var total: Int { days.map(\.count).reduce(0, +) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(total == 1 ? "1 review this week" : "\(total) reviews this week")
                .font(theme.display(18, relativeTo: .headline, classic: .app(.headline)))
                .foregroundStyle(theme.textPrimary)

            if total == 0 {
                Text("No reviews yet. Study some cards to see your progress here.")
                    .foregroundStyle(theme.textMuted)
            } else {
                Chart(days) { day in
                    BarMark(
                        x: .value("Day", day.day, unit: .day),
                        y: .value("Reviews", day.count)
                    )
                    .foregroundStyle(theme.primary)
                    // VoiceOver reads each bar, e.g. "Monday, 3 reviews".
                    .accessibilityLabel(day.day.formatted(.dateTime.weekday(.wide)))
                    .accessibilityValue(day.count == 1 ? "1 review" : "\(day.count) reviews")
                }
                .chartYAxis {
                    if !theme.isClassic {
                        AxisMarks { _ in
                            AxisGridLine().foregroundStyle(theme.accent.opacity(0.3))
                            AxisValueLabel()
                        }
                    } else {
                        AxisMarks()
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        // "Mon" normally, "M" at the largest text sizes so the labels don't overlap.
                        AxisValueLabel(
                            format: .dateTime.weekday(dynamicTypeSize.isAccessibilitySize ? .narrow : .abbreviated),
                            centered: true
                        )
                    }
                }
                .frame(height: chartHeight)
                .id(dynamicTypeSize.isAccessibilitySize)
            }
        }
        .padding(.vertical, 8)
    }
}

extension Card.Stage {
    /// Classic keeps blue, orange and green. Heights uses its mastery colors.
    func color(_ theme: Theme) -> Color {
        if theme.isClassic {
            switch self {
            case .new: return .blue
            case .learning: return .orange
            case .mastered: return .green
            }
        }
        return theme.color(for: self)
    }
}

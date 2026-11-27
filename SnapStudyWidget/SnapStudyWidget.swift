import WidgetKit
import SwiftUI

/// One moment of the widget: what the app last shared, read from the App Group.
struct StudyEntry: TimelineEntry {
    let date: Date
    let snapshot: StudySnapshot?

    /// No snapshot yet, or one older than a day, means the app should be opened.
    var needsRefresh: Bool {
        guard let snapshot else { return true }
        return date.timeIntervalSince(snapshot.updatedAt) > 24 * 60 * 60
    }

    /// The deck with the most due cards, for the line under the count.
    var busiestDeck: DeckSummary? {
        snapshot?.decks.filter { $0.dueCount > 0 }.max { $0.dueCount < $1.dueCount }
    }

    static let sample = StudyEntry(date: .now, snapshot: StudySnapshot(
        updatedAt: .now, dueCount: 14, nextDue: [],
        decks: [DeckSummary(id: "fi", title: "Fixed Income", dueCount: 6)],
        revealedCardId: nil))
}

/// Gives WidgetKit the entries to show. The app also asks for a reload whenever
/// the snapshot changes, so the 30 minute refresh is only a backstop.
struct StudyProvider: TimelineProvider {
    func placeholder(in context: Context) -> StudyEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping (StudyEntry) -> Void) {
        completion(context.isPreview ? .sample : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StudyEntry>) -> Void) {
        let entry = currentEntry()
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: entry.date) ?? entry.date
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }

    private func currentEntry() -> StudyEntry {
        StudyEntry(date: .now, snapshot: StudySnapshot.load(from: AppGroup.defaults))
    }
}

/// The small home screen widget: how many cards are due right now.
struct DueCountView: View {
    let entry: StudyEntry

    var body: some View {
        if entry.needsRefresh {
            message("Open SnapStudy to refresh", systemImage: "arrow.clockwise")
        } else if let snapshot = entry.snapshot, snapshot.dueCount > 0 {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "rectangle.stack")
                    .foregroundStyle(.tint)
                Spacer(minLength: 0)
                Text("\(snapshot.dueCount)")
                    .font(.system(.largeTitle, design: .rounded).bold())
                    .contentTransition(.numericText())
                Text(snapshot.dueCount == 1 ? "card due" : "cards due")
                    .font(.headline)
                if let deck = entry.busiestDeck {
                    Text("\(deck.dueCount) in \(deck.title)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            message("All caught up", systemImage: "checkmark.circle.fill")
        }
    }

    private func message(_ text: String, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title)
                .foregroundStyle(.tint)
            Text(text)
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SnapStudyWidget: Widget {
    let kind = "SnapStudyWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StudyProvider()) { entry in
            DueCountView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Cards Due")
        .description("See how many cards are due. Tap to open SnapStudy.")
        .supportedFamilies([.systemSmall])
    }
}

#Preview(as: .systemSmall) {
    SnapStudyWidget()
} timeline: {
    StudyEntry.sample
    StudyEntry(date: .now, snapshot: StudySnapshot(updatedAt: .now, dueCount: 0, nextDue: [], decks: [], revealedCardId: nil))
    StudyEntry(date: .now, snapshot: nil)
}

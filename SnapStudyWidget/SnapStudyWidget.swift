import WidgetKit
import SwiftUI
import AppIntents

/// One moment of the widget: what the app last shared, read from the App Group.
struct StudyEntry: TimelineEntry {
    let date: Date
    let snapshot: StudySnapshot?
    /// The Labs flag. When it is off, every size shows the plain due count.
    var interactive = false

    /// No snapshot yet, or one older than a day, means the app should be opened.
    var needsRefresh: Bool {
        guard let snapshot else { return true }
        return date.timeIntervalSince(snapshot.updatedAt) > 24 * 60 * 60
    }

    /// The deck with the most due cards, for the line under the count.
    var busiestDeck: DeckSummary? {
        snapshot?.decks.filter { $0.dueCount > 0 }.max { $0.dueCount < $1.dueCount }
    }

    /// The card to answer on the medium and large widgets.
    var topCard: WidgetCard? {
        interactive && !needsRefresh ? snapshot?.nextDue.first : nil
    }

    static let sampleCard = WidgetCard(
        id: "sample", deckId: "fi", deckTitle: "Fixed Income",
        front: "What does duration measure?",
        back: "How sensitive a bond's price is to changes in interest rates.")

    static let sample = StudyEntry(date: .now, snapshot: StudySnapshot(
        updatedAt: .now, dueCount: 14, nextDue: [sampleCard],
        decks: [DeckSummary(id: "fi", title: "Fixed Income", dueCount: 6)],
        revealedCardId: nil), interactive: true)
}

/// Gives WidgetKit the entries to show. The app and the widget buttons also ask
/// for a reload whenever the snapshot changes, so the 30 minute refresh is a backstop.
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
        StudyEntry(date: .now, snapshot: StudySnapshot.load(from: AppGroup.snapshotFile),
                   interactive: AppGroup.siriAndWidgetsEnabled)
    }
}

/// Picks the layout for each widget size.
struct StudyWidgetView: View {
    let entry: StudyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryRectangular:
            LockScreenView(entry: entry)
        case .systemMedium, .systemLarge:
            if let card = entry.topCard, let snapshot = entry.snapshot {
                CardWidgetView(card: card, snapshot: snapshot, isLarge: family == .systemLarge)
            } else {
                DueCountView(entry: entry)
            }
        default:
            DueCountView(entry: entry)
        }
    }
}

/// The small home screen widget, and the fallback for the bigger sizes:
/// how many cards are due right now.
struct DueCountView: View {
    let entry: StudyEntry

    var body: some View {
        if entry.needsRefresh {
            WidgetMessage(text: "Open SnapStudy to refresh", systemImage: "arrow.clockwise")
        } else if let snapshot = entry.snapshot, snapshot.dueCount > 0 {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "rectangle.stack")
                    .foregroundStyle(.tint)
                Spacer(minLength: 0)
                Text("\(snapshot.dueCount)")
                    .font(.system(.largeTitle, design: .rounded).bold())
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
            WidgetMessage(text: "All caught up", systemImage: "checkmark.circle.fill")
        }
    }
}

/// A due card you can flip and rate right on the home screen.
struct CardWidgetView: View {
    let card: WidgetCard
    let snapshot: StudySnapshot
    let isLarge: Bool

    private var isRevealed: Bool { snapshot.revealedCardId == card.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isRevealed ? "Answer" : "Question")
                .font(.caption.bold())
                .foregroundStyle(.tint)
            // Answers run longer than questions, so they get a slightly smaller font.
            // No custom transition: widgets redraw as still snapshots, and WidgetKit's
            // own fade keeps the label, text and buttons in step.
            Text(isRevealed ? card.back : card.front)
                .font(isLarge ? .title3 : (isRevealed ? .subheadline : .headline))
                .lineLimit(isLarge ? 8 : 3)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if isRevealed {
                RatingButtons(cardId: card.id, isLarge: isLarge)
                    .transition(.identity)
            } else {
                Button(intent: RevealAnswerIntent(cardId: card.id)) {
                    Label("Show answer", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .tint(.accentColor)
                .transition(.identity)
            }
            HStack(spacing: 4) {
                Text("\(snapshot.dueCount)")
                Text("due · \(card.deckTitle)")
                    .lineLimit(1)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

/// Again and Got it on the medium widget, all four ratings on the large one.
struct RatingButtons: View {
    let cardId: String
    let isLarge: Bool

    /// Rating raw values: 0 Again, 3 Hard, 4 Good, 5 Easy.
    private var choices: [(title: String, rating: Int, color: Color)] {
        isLarge
            ? [("Again", 0, .red), ("Hard", 3, .orange), ("Good", 4, .green), ("Easy", 5, .blue)]
            : [("Again", 0, .red), ("Got it", 4, .green)]
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(choices, id: \.rating) { choice in
                Button(intent: RateWidgetCardIntent(cardId: cardId, rating: choice.rating)) {
                    Text(choice.title)
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                }
                .tint(choice.color)
            }
        }
    }
}

/// The lock screen widget: the due count and the next question. Tapping opens the app.
struct LockScreenView: View {
    let entry: StudyEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if entry.needsRefresh {
                Text("Open SnapStudy")
                    .font(.headline)
            } else if let snapshot = entry.snapshot, snapshot.dueCount > 0 {
                Label("\(snapshot.dueCount) due", systemImage: "rectangle.stack")
                    .font(.headline)
                if let card = snapshot.nextDue.first {
                    Text(card.front)
                        .font(.caption)
                        .lineLimit(2)
                }
            } else {
                Label("All caught up", systemImage: "checkmark.circle")
                    .font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WidgetMessage: View {
    let text: String
    let systemImage: String

    var body: some View {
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
            StudyWidgetView(entry: entry)
                // No animation between states. By default a widget blurs and fades
                // its text when the content changes, and that animation can stall
                // on screen and leave the old card showing. Instant is always right.
                .contentTransition(.identity)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Cards Due")
        .description("See what's due. With Siri and Widgets on in Labs, answer cards right here.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

#Preview("Small", as: .systemSmall) {
    SnapStudyWidget()
} timeline: {
    StudyEntry.sample
    StudyEntry(date: .now, snapshot: StudySnapshot(updatedAt: .now, dueCount: 0, nextDue: [], decks: [], revealedCardId: nil))
    StudyEntry(date: .now, snapshot: nil)
}

#Preview("Medium", as: .systemMedium) {
    SnapStudyWidget()
} timeline: {
    StudyEntry.sample
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot?.revealing("sample"), interactive: true)
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot, interactive: false)
}

#Preview("Large", as: .systemLarge) {
    SnapStudyWidget()
} timeline: {
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot?.revealing("sample"), interactive: true)
}

#Preview("Lock screen", as: .accessoryRectangular) {
    SnapStudyWidget()
} timeline: {
    StudyEntry.sample
}

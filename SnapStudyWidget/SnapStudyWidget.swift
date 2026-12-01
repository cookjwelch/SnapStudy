import WidgetKit
import SwiftUI
import AppIntents

/// One moment of the widget: what the app last shared, read from the App Group.
struct StudyEntry: TimelineEntry {
    let date: Date
    let snapshot: StudySnapshot?
    /// The Labs flag. When it is off, every size shows the plain due count.
    var interactive = false
    /// The Appearance choice the app mirrored into the App Group.
    var choice = ThemeChoice.classic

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
                   interactive: AppGroup.siriAndWidgetsEnabled,
                   choice: ThemeChoice(stored: AppGroup.defaults?.string(forKey: ThemeChoice.storageKey)))
    }
}

/// The colors a widget size draws with. Classic keeps the system styles exactly as
/// they were; Heights and Index Card use the palette that the app's Appearance setting picked.
struct WidgetLook {
    let palette: HeightsPalette?
    /// True when the widget sits on the brand color (the small size).
    let onHeader: Bool
    /// Heights draws titles in a serif. Index Card keeps SF Pro, rounded for the big count.
    let serif: Bool

    init(choice: ThemeChoice, isDark: Bool, family: WidgetFamily) {
        switch choice.variant(isDark: isDark) {
        case .classic: palette = nil
        case .heightsLight: palette = .light
        case .heightsNight: palette = .night
        case .indexCardLight: palette = IndexCardPalette.light.widgetPalette
        case .indexCardNight: palette = IndexCardPalette.night.widgetPalette
        }
        serif = choice == .heights || choice == .heightsAlwaysLight
        onHeader = family == .systemSmall
    }

    var isHeights: Bool { palette != nil }

    /// Main text.
    var text: AnyShapeStyle {
        guard let palette else { return AnyShapeStyle(.primary) }
        return AnyShapeStyle(Color(hex: onHeader ? palette.textOnHeader : palette.textPrimary))
    }

    var secondary: AnyShapeStyle {
        guard let palette else { return AnyShapeStyle(.secondary) }
        return AnyShapeStyle(Color(hex: onHeader ? palette.accentOnPrimary : palette.textMuted))
    }

    /// Icons and small labels. Gold on maroon, maroon (or gold at night) on ivory.
    var accent: AnyShapeStyle {
        guard let palette else { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(Color(hex: onHeader ? palette.accentOnPrimary : palette.textAccent))
    }

    /// The big count on the small widget.
    var number: AnyShapeStyle {
        guard let palette else { return AnyShapeStyle(.primary) }
        return AnyShapeStyle(Color(hex: palette.accentOnPrimary))
    }

    var font: Font.Design { serif ? .serif : .rounded }

    /// Atkinson Hyperlegible in Classic. Heights keeps the system font.
    func text(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        if !isHeights { return .app(style, weight: weight ?? .regular) }
        let base = Font.system(style)
        return weight.map { base.weight($0) } ?? base
    }

    /// Playfair Display in Heights (the files are bundled in the widget too), Apple's serif if missing.
    /// Index Card uses SF Pro: heavy and rounded for numbers, bold for questions.
    func display(_ size: CGFloat, relativeTo style: Font.TextStyle, bold: Bool) -> Font {
        if !serif {
            // Scaled by hand so it still grows with the person's text size.
            let scaled = UIFontMetrics.default.scaledValue(for: size)
            return bold ? .system(size: scaled, weight: .heavy, design: .rounded) : .system(size: scaled, weight: .bold)
        }
        let name = bold ? "PlayfairDisplay-Bold" : "PlayfairDisplay-SemiBold"
        if UIFont(name: name, size: size) != nil {
            return .custom(name, size: size, relativeTo: style)
        }
        return .system(style, design: .serif, weight: bold ? .bold : .semibold)
    }

    /// What sits behind the widget.
    @ViewBuilder var background: some View {
        if let palette {
            ZStack(alignment: .top) {
                Color(hex: onHeader ? palette.headerBackground : palette.background)
                if !onHeader {
                    Rectangle().fill(Color(hex: palette.accent)).frame(height: 5)
                }
            }
        } else {
            Rectangle().fill(.fill.tertiary)
        }
    }
}

extension Color {
    /// A color from a hex number like 0x8A100B.
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Picks the layout for each widget size.
struct StudyWidgetView: View {
    let entry: StudyEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let look = WidgetLook(choice: entry.choice, isDark: colorScheme == .dark, family: family)
        content(look)
            // No animation between states. By default a widget blurs and fades
            // its text when the content changes, and that animation can stall
            // on screen and leave the old card showing. Instant is always right.
            .contentTransition(.identity)
            // The lock screen widget stays system-styled in every theme.
            .containerBackground(for: .widget) {
                if family == .accessoryRectangular {
                    Rectangle().fill(.fill.tertiary)
                } else {
                    look.background
                }
            }
    }

    @ViewBuilder
    private func content(_ look: WidgetLook) -> some View {
        switch family {
        case .accessoryRectangular:
            LockScreenView(entry: entry)
        case .systemMedium, .systemLarge:
            if let card = entry.topCard, let snapshot = entry.snapshot {
                CardWidgetView(card: card, snapshot: snapshot, isLarge: family == .systemLarge, look: look)
            } else {
                DueCountView(entry: entry, look: look)
            }
        default:
            DueCountView(entry: entry, look: look)
        }
    }
}

/// The small home screen widget, and the fallback for the bigger sizes:
/// how many cards are due right now.
struct DueCountView: View {
    let entry: StudyEntry
    let look: WidgetLook

    var body: some View {
        if entry.needsRefresh {
            WidgetMessage(text: "Open SnapStudy to refresh", systemImage: "arrow.clockwise", look: look)
        } else if let snapshot = entry.snapshot, snapshot.dueCount > 0 {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "rectangle.stack")
                    .foregroundStyle(look.accent)
                Spacer(minLength: 0)
                Text("\(snapshot.dueCount)")
                    .font(look.isHeights ? look.display(44, relativeTo: .largeTitle, bold: true)
                                         : look.text(.largeTitle, weight: .bold))
                    .foregroundStyle(look.isHeights ? look.number : look.text)
                Text(snapshot.dueCount == 1 ? "card due" : "cards due")
                    .font(look.text(.headline))
                    .foregroundStyle(look.text)
                if let deck = entry.busiestDeck {
                    Text("\(deck.dueCount) in \(deck.title)")
                        .font(look.text(.caption))
                        .foregroundStyle(look.secondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            WidgetMessage(text: "All caught up", systemImage: "checkmark.circle.fill", look: look)
        }
    }
}

/// A due card you can flip and rate right on the home screen.
struct CardWidgetView: View {
    let card: WidgetCard
    let snapshot: StudySnapshot
    let isLarge: Bool
    let look: WidgetLook

    private var isRevealed: Bool { snapshot.revealedCardId == card.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isRevealed ? "Answer" : "Question")
                .font(look.text(.caption, weight: .bold))
                .foregroundStyle(look.accent)
            // Answers run longer than questions, so they get a slightly smaller font.
            // No custom transition: widgets redraw as still snapshots, and WidgetKit's
            // own fade keeps the label, text and buttons in step.
            Text(isRevealed ? card.back : card.front)
                .font(look.isHeights && !isRevealed
                      ? look.display(isLarge ? 22 : 17, relativeTo: isLarge ? .title3 : .headline, bold: false)
                      : (isLarge ? look.text(.title3) : (isRevealed ? look.text(.subheadline) : look.text(.headline))))
                .foregroundStyle(look.text)
                .lineLimit(isLarge ? 8 : 3)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if isRevealed {
                RatingButtons(cardId: card.id, isLarge: isLarge, look: look)
                    .transition(.identity)
            } else {
                Button(intent: RevealAnswerIntent(cardId: card.id)) {
                    Label("Show answer", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                        .modifier(HeightsFill(look: look))
                }
                .modifier(RevealButtonStyle(look: look))
                .transition(.identity)
            }
            HStack(spacing: 4) {
                Text("\(snapshot.dueCount)")
                Text("due · \(card.deckTitle)")
                    .lineLimit(1)
            }
            .font(look.text(.caption2))
            .foregroundStyle(look.secondary)
        }
    }
}

/// Classic keeps the tinted system button; Heights draws a solid maroon one.
private struct RevealButtonStyle: ViewModifier {
    let look: WidgetLook

    func body(content: Content) -> some View {
        if look.isHeights {
            content.buttonStyle(.plain)
        } else {
            content.tint(.accentColor)
        }
    }
}

/// A solid rounded fill for the Heights buttons. Does nothing in Classic.
private struct HeightsFill: ViewModifier {
    let look: WidgetLook
    var fill: UInt32?
    var foreground: UInt32?

    func body(content: Content) -> some View {
        if let palette = look.palette {
            content
                .font(look.text(.subheadline, weight: .bold))
                .padding(.vertical, 8)
                .foregroundStyle(Color(hex: foreground ?? palette.textOnHeader))
                .background(Color(hex: fill ?? palette.primary), in: .rect(cornerRadius: 12))
        } else {
            content
        }
    }
}

/// Again and Got it on the medium widget, all four ratings on the large one.
struct RatingButtons: View {
    let cardId: String
    let isLarge: Bool
    let look: WidgetLook

    /// Rating raw values: 0 Again, 3 Hard, 4 Good, 5 Easy.
    private var choices: [(title: String, rating: Int, color: Color)] {
        isLarge
            ? [("Again", 0, .red), ("Hard", 3, .orange), ("Good", 4, .green), ("Easy", 5, .blue)]
            : [("Again", 0, .red), ("Got it", 4, .green)]
    }

    /// The Heights rating colors for a rating raw value.
    private func pair(_ rating: Int, _ palette: HeightsPalette) -> HeightsPalette.Pair {
        switch rating {
        case 0: palette.again
        case 3: palette.hard
        case 5: palette.easy
        default: palette.good
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(choices, id: \.rating) { choice in
                Button(intent: RateWidgetCardIntent(cardId: cardId, rating: choice.rating)) {
                    Text(choice.title)
                        .font(look.text(.subheadline, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .modifier(HeightsFill(look: look,
                                              fill: look.palette.map { pair(choice.rating, $0).background },
                                              foreground: look.palette.map { pair(choice.rating, $0).foreground }))
                }
                .modifier(RatingStyle(look: look, color: choice.color))
            }
        }
    }
}

private struct RatingStyle: ViewModifier {
    let look: WidgetLook
    let color: Color

    func body(content: Content) -> some View {
        if look.isHeights {
            content.buttonStyle(.plain)
        } else {
            content.tint(color)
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
    let look: WidgetLook

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(look.text(.title))
                .foregroundStyle(look.accent)
            Text(text)
                .font(look.text(.headline))
                .foregroundStyle(look.text)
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

#Preview("Small Heights", as: .systemSmall) {
    SnapStudyWidget()
} timeline: {
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot, interactive: true, choice: .heights)
}

#Preview("Medium Heights", as: .systemMedium) {
    SnapStudyWidget()
} timeline: {
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot, interactive: true, choice: .heights)
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot?.revealing("sample"), interactive: true, choice: .heights)
}

#Preview("Small Index Card", as: .systemSmall) {
    SnapStudyWidget()
} timeline: {
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot, interactive: true, choice: .indexCard)
}

#Preview("Medium Index Card", as: .systemMedium) {
    SnapStudyWidget()
} timeline: {
    StudyEntry(date: .now, snapshot: StudyEntry.sample.snapshot?.revealing("sample"), interactive: true, choice: .indexCard)
}

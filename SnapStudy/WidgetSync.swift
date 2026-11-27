import AppIntents
import Foundation
import WidgetKit

extension StudySnapshot {
    /// Builds the snapshot from the app's decks and cards. Pure, so it is unit tested.
    /// `revealedCardId` is kept only if that card is still the one on the widget.
    /// `pendingCardIds` are cards already rated on the widget that the app hasn't
    /// applied yet. They are left out, so they don't pop back onto the widget.
    static func make(decks: [Deck], cards: [Card], revealedCardId: String? = nil,
                     pendingCardIds: Set<String> = [], now: Date = .now) -> StudySnapshot {
        let cards = cards.filter { !pendingCardIds.contains($0.id ?? "") }
        let titles = Dictionary(decks.compactMap { deck in deck.id.map { ($0, deck.title) } },
                                uniquingKeysWith: { first, _ in first })
        let due = cards.filter { $0.dueDate <= now }.sorted { $0.dueDate < $1.dueDate }
        let nextDue = due.prefix(maxCards).compactMap { card -> WidgetCard? in
            guard let id = card.id else { return nil }
            return WidgetCard(id: id, deckId: card.deckId, deckTitle: titles[card.deckId] ?? "",
                              front: truncated(card.front), back: truncated(card.back))
        }
        let summaries = decks.compactMap { deck -> DeckSummary? in
            guard let id = deck.id else { return nil }
            return DeckSummary(id: id, title: deck.title, dueCount: due.filter { $0.deckId == id }.count)
        }
        return StudySnapshot(
            updatedAt: now,
            dueCount: due.count,
            nextDue: nextDue,
            decks: summaries,
            revealedCardId: nextDue.first?.id == revealedCardId ? revealedCardId : nil
        )
    }
}

/// Keeps the widget's copy of your studying up to date.
@MainActor
enum WidgetSync {
    /// Writes a fresh snapshot to the App Group storage and asks the widgets to redraw.
    static func write(decks: [Deck], cards: [Card]) {
        let shared = SharedDefaults.shared
        let previous = StudySnapshot.load(from: shared)
        let pending = Set(PendingRatingQueue(defaults: shared).all().map(\.cardId))
        StudySnapshot.make(decks: decks, cards: cards, revealedCardId: previous?.revealedCardId,
                           pendingCardIds: pending).save(to: shared)
        WidgetCenter.shared.reloadAllTimelines()

        // When decks are added, renamed or deleted, teach Siri the new names.
        let titles = decks.map(\.title)
        if titles != lastDeckTitles {
            lastDeckTitles = titles
            SnapStudyShortcuts.updateAppShortcutParameters()
        }
    }

    private static var lastDeckTitles: [String] = []

    /// Removes the snapshot, for example after signing out, so no one else's cards show.
    static func clear() {
        StudySnapshot.clear(from: SharedDefaults.shared)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

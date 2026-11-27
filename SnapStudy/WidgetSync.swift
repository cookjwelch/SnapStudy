import AppIntents
import CoreSpotlight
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
        let previous = StudySnapshot.load(from: AppGroup.snapshotFile)
        let pending = Set(PendingRatingQueue(file: AppGroup.queueFile).all().map(\.cardId))
        let snapshot = StudySnapshot.make(decks: decks, cards: cards, revealedCardId: previous?.revealedCardId,
                                          pendingCardIds: pending)
        snapshot.save(to: AppGroup.snapshotFile)
        updateSpotlight(decks: snapshot.decks)
        WidgetCenter.shared.reloadAllTimelines()

        // When decks are added, renamed or deleted, teach Siri the new names.
        let titles = decks.map(\.title)
        if titles != lastDeckTitles {
            lastDeckTitles = titles
            SnapStudyShortcuts.updateAppShortcutParameters()
        }
    }

    private static var lastDeckTitles: [String] = []

    /// What Spotlight was last told, so it is only updated when something changes.
    private struct SpotlightState: Equatable {
        let enabled: Bool
        let titles: [String]
    }
    private static var lastSpotlight: SpotlightState?

    /// Puts the decks into Spotlight when Siri and Widgets is on, and takes them out
    /// when it is off. Old entries are removed first, so deleted decks disappear too.
    static func updateSpotlight(decks: [DeckSummary]) {
        let state = SpotlightState(enabled: AppGroup.siriAndWidgetsEnabled, titles: decks.map(\.title))
        guard state != lastSpotlight else { return }
        lastSpotlight = state
        let entities = decks.map(DeckEntity.init)
        Task {
            do {
                try await CSSearchableIndex.default().deleteAppEntities(ofType: DeckEntity.self)
                if state.enabled {
                    try await CSSearchableIndex.default().indexAppEntities(entities)
                }
            } catch {
                print("😡 ERROR: \(error.localizedDescription) updating decks in Spotlight")
            }
        }
    }

    /// Removes the snapshot, for example after signing out, so no one else's cards show.
    static func clear() {
        StudySnapshot.clear(file: AppGroup.snapshotFile)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

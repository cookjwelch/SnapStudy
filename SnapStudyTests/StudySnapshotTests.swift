import Testing
import Foundation
@testable import SnapStudy

struct StudySnapshotTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func deck(_ id: String, _ title: String) -> Deck {
        var deck = Deck(title: title, sourcePageCount: 1)
        deck.id = id
        return deck
    }

    func card(_ id: String, deck: String, dueInHours: Double, front: String = "Q") -> Card {
        var card = Card(id: id, deckId: deck, front: front, back: "A")
        card.dueDate = now.addingTimeInterval(dueInHours * 3_600)
        return card
    }

    @Test func dueCardsComeOldestFirstAndCountPerDeck() {
        let decks = [deck("fi", "Fixed Income"), deck("mk", "Marketing")]
        let cards = [
            card("later", deck: "fi", dueInHours: -1),
            card("first", deck: "mk", dueInHours: -5),
            card("notDue", deck: "fi", dueInHours: 3),
            card("second", deck: "fi", dueInHours: -2),
        ]
        let snapshot = StudySnapshot.make(decks: decks, cards: cards, now: now)
        #expect(snapshot.dueCount == 3)
        #expect(snapshot.nextDue.map(\.id) == ["first", "second", "later"])
        #expect(snapshot.nextDue.first?.deckTitle == "Marketing")
        #expect(snapshot.decks.first { $0.id == "fi" }?.dueCount == 2)
        #expect(snapshot.decks.first { $0.id == "mk" }?.dueCount == 1)
    }

    @Test func atMostTenCardsAndLongTextIsShortened() {
        let long = String(repeating: "word ", count: 60)
        let cards = (0..<15).map { card("c\($0)", deck: "fi", dueInHours: -Double($0), front: long) }
        let snapshot = StudySnapshot.make(decks: [deck("fi", "Fixed Income")], cards: cards, now: now)
        #expect(snapshot.dueCount == 15)
        #expect(snapshot.nextDue.count == StudySnapshot.maxCards)
        #expect(snapshot.nextDue.allSatisfy { $0.front.count <= StudySnapshot.maxTextLength })
        #expect(snapshot.nextDue.first?.front.hasSuffix("…") == true)
    }

    @Test func revealedCardIsKeptOnlyIfItIsStillOnTop() {
        let cards = [card("top", deck: "fi", dueInHours: -2), card("next", deck: "fi", dueInHours: -1)]
        let decks = [deck("fi", "Fixed Income")]
        #expect(StudySnapshot.make(decks: decks, cards: cards, revealedCardId: "top", now: now).revealedCardId == "top")
        #expect(StudySnapshot.make(decks: decks, cards: cards, revealedCardId: "next", now: now).revealedCardId == nil)
    }

    @Test func snapshotSurvivesSavingAndLoading() {
        let name = "StudySnapshotTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else {
            Issue.record("Could not create test UserDefaults")
            return
        }
        defer { defaults.removePersistentDomain(forName: name) }
        let snapshot = StudySnapshot.make(decks: [deck("fi", "Fixed Income")],
                                          cards: [card("a", deck: "fi", dueInHours: -1)], now: now)
        snapshot.save(to: defaults)
        let loaded = StudySnapshot.load(from: defaults)
        #expect(loaded?.dueCount == 1)
        #expect(loaded?.nextDue.first?.id == "a")
        StudySnapshot.clear(from: defaults)
        #expect(StudySnapshot.load(from: defaults) == nil)
    }
}

struct WidgetSnapshotChangeTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func snapshot() -> StudySnapshot {
        StudySnapshot(
            updatedAt: now, dueCount: 3,
            nextDue: [
                WidgetCard(id: "a", deckId: "fi", deckTitle: "Fixed Income", front: "Q1", back: "A1"),
                WidgetCard(id: "b", deckId: "mk", deckTitle: "Marketing", front: "Q2", back: "A2"),
            ],
            decks: [DeckSummary(id: "fi", title: "Fixed Income", dueCount: 2),
                    DeckSummary(id: "mk", title: "Marketing", dueCount: 1)],
            revealedCardId: nil)
    }

    @Test func onlyTheTopCardCanBeRevealed() {
        #expect(snapshot().revealing("a").revealedCardId == "a")
        #expect(snapshot().revealing("b").revealedCardId == nil)
    }

    @Test func ratingACardRemovesItAndLowersTheCounts() {
        let after = snapshot().revealing("a").removing("a")
        #expect(after.nextDue.map(\.id) == ["b"])
        #expect(after.dueCount == 2)
        #expect(after.decks.first { $0.id == "fi" }?.dueCount == 1)
        #expect(after.decks.first { $0.id == "mk" }?.dueCount == 1)
        #expect(after.revealedCardId == nil)
    }

    @Test func ratingAnUnknownCardChangesNothing() {
        let after = snapshot().removing("gone")
        #expect(after.dueCount == 3)
        #expect(after.nextDue.count == 2)
    }

    @Test func cardsWaitingInTheQueueStayOffTheWidget() {
        var deck = Deck(title: "Fixed Income", sourcePageCount: 1)
        deck.id = "fi"
        var rated = Card(id: "rated", deckId: "fi", front: "Q", back: "A")
        rated.dueDate = now.addingTimeInterval(-60)
        var other = Card(id: "other", deckId: "fi", front: "Q", back: "A")
        other.dueDate = now.addingTimeInterval(-30)
        let made = StudySnapshot.make(decks: [deck], cards: [rated, other], pendingCardIds: ["rated"], now: now)
        #expect(made.nextDue.map(\.id) == ["other"])
        #expect(made.dueCount == 1)
    }
}

struct PendingRatingQueueTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func makeQueue() -> (PendingRatingQueue, UserDefaults)? {
        let name = "PendingRatingQueueTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else { return nil }
        defaults.removePersistentDomain(forName: name)
        return (PendingRatingQueue(defaults: defaults), defaults)
    }

    func rating(_ cardId: String, _ value: Int = 4, secondsAgo: Double) -> PendingRating {
        PendingRating(cardId: cardId, rating: value, ratedAt: now.addingTimeInterval(-secondsAgo))
    }

    @Test func appendReadAndClear() {
        guard let (queue, _) = makeQueue() else {
            Issue.record("Could not create test UserDefaults")
            return
        }
        #expect(queue.all().isEmpty)
        queue.append(rating("a", secondsAgo: 10))
        queue.append(rating("b", secondsAgo: 5))
        #expect(queue.all().map(\.cardId) == ["a", "b"])
        queue.clear()
        #expect(queue.all().isEmpty)
    }

    @Test func removingHandledEntriesKeepsNewOnes() {
        guard let (queue, _) = makeQueue() else {
            Issue.record("Could not create test UserDefaults")
            return
        }
        queue.append(rating("a", secondsAgo: 10))
        let handled = queue.all()
        // The widget adds another rating while the app is applying the first one.
        queue.append(rating("b", secondsAgo: 1))
        queue.remove(handled)
        #expect(queue.all().map(\.cardId) == ["b"])
    }

    @Test func resolveKeepsTheEarliestPerCardAndSkipsDeletedCards() {
        let entries = [
            rating("a", 0, secondsAgo: 5),     // later duplicate of "a"
            rating("gone", secondsAgo: 8),     // card was deleted
            rating("a", 4, secondsAgo: 20),    // earliest "a"
            rating("b", 5, secondsAgo: 12),
        ]
        let resolved = PendingRatingQueue.resolve(entries, existingCardIds: ["a", "b"])
        #expect(resolved.map(\.cardId) == ["a", "b"])
        #expect(resolved.first?.rating == 4)
    }
}

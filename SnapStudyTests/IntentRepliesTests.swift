import Testing
import Foundation
@testable import SnapStudy

struct IntentRepliesTests {
    let decks = [
        DeckSummary(id: "fi", title: "Fixed Income Module 9", dueCount: 6),
        DeckSummary(id: "mk", title: "Marketing Strategy", dueCount: 8),
        DeckSummary(id: "op", title: "Operations", dueCount: 0),
    ]

    func snapshot(_ decks: [DeckSummary]) -> StudySnapshot {
        StudySnapshot(updatedAt: .now, dueCount: decks.reduce(0) { $0 + $1.dueCount },
                      nextDue: [], decks: decks, revealedCardId: nil)
    }

    @Test func deckNamesMatchIgnoringCase() {
        #expect(IntentReplies.decks(matching: "fixed income", in: decks).map(\.id) == ["fi"])
        #expect(IntentReplies.decks(matching: "STRATEGY", in: decks).map(\.id) == ["mk"])
        #expect(IntentReplies.decks(matching: "  ", in: decks).count == 3)
        #expect(IntentReplies.decks(matching: "Physics", in: decks).isEmpty)
    }

    @Test func dueCountNamesTheBusiestDeck() {
        #expect(IntentReplies.dueCount(snapshot(decks)) == "You have 14 cards due, 8 in Marketing Strategy.")
    }

    @Test func dueCountForOneDeckOrNothing() {
        #expect(IntentReplies.dueCount(snapshot([DeckSummary(id: "fi", title: "Fixed Income", dueCount: 3)]))
                == "You have 3 cards due, all in Fixed Income.")
        #expect(IntentReplies.dueCount(snapshot([DeckSummary(id: "fi", title: "Fixed Income", dueCount: 1)]))
                == "You have 1 card due, in Fixed Income.")
        #expect(IntentReplies.dueCount(snapshot([])) == "You're all caught up. No cards are due.")
        #expect(IntentReplies.dueCount(nil) == IntentReplies.noSnapshot)
    }

    @Test func startReviewSaysWhatOpens() {
        #expect(IntentReplies.startReview(deckTitle: "Fixed Income", dueCount: 6) == "Opening Fixed Income: 6 cards due.")
        #expect(IntentReplies.startReview(deckTitle: nil, dueCount: 1) == "Opening your review: 1 card due.")
        #expect(IntentReplies.startReview(deckTitle: "Fixed Income", dueCount: 0)
                == "Nothing is due in Fixed Income, so here's a practice round.")
        #expect(IntentReplies.startReview(deckTitle: nil, dueCount: 0)
                == "Nothing is due, so here's a practice round of all your cards.")
    }
}

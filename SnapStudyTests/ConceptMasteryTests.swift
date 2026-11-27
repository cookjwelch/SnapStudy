import Testing
import Foundation
@testable import SnapStudy

struct ConceptMasteryTests {
    func card(_ id: String, interval: Int, reviewed: Bool = true) -> Card {
        var card = Card(id: id, deckId: "deck", front: "Q", back: "A")
        card.interval = interval
        card.lastReviewed = reviewed ? Date(timeIntervalSince1970: 1_800_000_000) : nil
        return card
    }

    @Test func conceptWithOnlyNewCardsIsUnstudied() {
        let cards = ["a": card("a", interval: 0, reviewed: false), "b": card("b", interval: 0, reviewed: false)]
        let mastery = ConceptMastery.mastery(of: ["a", "b"], in: cards)
        #expect(mastery == nil)
        #expect(ConceptMastery.level(for: mastery) == .unstudied)
    }

    @Test func cardScoreIsCappedAtTwentyOneDays() {
        #expect(ConceptMastery.score(for: card("a", interval: 42)) == 1)
        #expect(ConceptMastery.score(for: card("b", interval: 0, reviewed: false)) == 0)
        #expect(abs(ConceptMastery.score(for: card("c", interval: 7)) - 1.0 / 3.0) < 0.0001)
    }

    @Test func masteryAveragesAllCardsIncludingNewOnes() {
        // One mastered card (1.0) and one new card (0.0) average to 0.5.
        let cards = ["a": card("a", interval: 30), "b": card("b", interval: 0, reviewed: false)]
        #expect(ConceptMastery.mastery(of: ["a", "b", "deleted"], in: cards) == 0.5)
    }

    @Test func colorThresholds() {
        #expect(ConceptMastery.level(for: 0.0) == .weak)
        #expect(ConceptMastery.level(for: 0.33) == .weak)
        #expect(ConceptMastery.level(for: 0.34) == .learning)
        #expect(ConceptMastery.level(for: 0.66) == .learning)
        #expect(ConceptMastery.level(for: 0.67) == .strong)
        #expect(ConceptMastery.level(for: 1.0) == .strong)
    }
}

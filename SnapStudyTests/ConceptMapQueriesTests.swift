import Testing
import Foundation
@testable import SnapStudy

struct ConceptMapQueriesTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    let map = ConceptMap(
        builtAt: Date(timeIntervalSince1970: 0),
        cardCountAtBuild: 4,
        deckIdsAtBuild: ["finance", "marketing"],
        nodes: [
            ConceptNode(id: "k1", name: "Net Present Value", summary: "", cardIds: ["a", "b"], deckIds: ["finance"]),
            ConceptNode(id: "k2", name: "Customer Lifetime Value", summary: "", cardIds: ["c"], deckIds: ["marketing"]),
            ConceptNode(id: "k3", name: "Discount Rate", summary: "", cardIds: ["b", "d"], deckIds: ["finance"]),
        ],
        links: [
            ConceptLink(from: "k1", to: "k2", label: "drives"),
            ConceptLink(from: "k3", to: "k1", label: "is used to calculate"),
        ]
    )

    func card(_ id: String, dueInDays: Double, interval: Int = 1, reviewed: Bool = true) -> Card {
        var card = Card(id: id, deckId: "deck", front: "Q", back: "A")
        card.dueDate = now.addingTimeInterval(dueInDays * 86_400)
        card.interval = interval
        card.lastReviewed = reviewed ? now.addingTimeInterval(-86_400) : nil
        return card
    }

    @Test func neighborsKnowTheirDirection() {
        let neighbors = ConceptMapQueries.neighbors(of: "k1", in: map)
        #expect(neighbors == [
            .init(id: "k2", label: "drives", outgoing: true),
            .init(id: "k3", label: "is used to calculate", outgoing: false),
        ])
    }

    @Test func clusterIncludesNeighborsCardsOnce() {
        // k1 has a, b; k2 has c; k3 has b (repeat), d.
        #expect(ConceptMapQueries.clusterCardIds(of: "k1", in: map) == ["a", "b", "c", "d"])
    }

    @Test func studyPlanUsesDueCardsOldestFirst() {
        let cards = ["a": card("a", dueInDays: -1), "b": card("b", dueInDays: 3), "c": card("c", dueInDays: -5)]
        let plan = ConceptMapQueries.studyPlan(cardIds: ["a", "b", "c"], cardsById: cards, now: now)
        #expect(plan.isPractice == false)
        #expect(plan.cards.map(\.id) == ["c", "a"])
    }

    @Test func studyPlanFallsBackToPracticeWhenNothingIsDue() {
        let cards = ["a": card("a", dueInDays: 2), "b": card("b", dueInDays: 6)]
        let plan = ConceptMapQueries.studyPlan(cardIds: ["a", "b"], cardsById: cards, now: now)
        #expect(plan.isPractice)
        #expect(plan.cards.count == 2)
    }

    @Test func weakestConceptsComeFirst() {
        let cards = [
            "a": card("a", dueInDays: 1, interval: 21), "b": card("b", dueInDays: 1, interval: 21),  // k1 strong
            "c": card("c", dueInDays: 0, interval: 0, reviewed: false),                              // k2 unstudied
            "d": card("d", dueInDays: 1, interval: 2),                                               // k3 middling
        ]
        // Studied concepts weakest first, then the unstudied one.
        let order = ConceptMapQueries.weakestFirst(map, cardsById: cards).map(\.node.id)
        #expect(order == ["k3", "k1", "k2"])
    }

    @Test func mapIsStaleWhenCardsOrDecksChange() {
        let finance = Deck(id: "finance", title: "Corporate Finance")
        let marketing = Deck(id: "marketing", title: "Marketing Strategy")
        let cards = ["a", "b", "c", "d"].map { id in
            Card(id: id, deckId: id == "c" ? "marketing" : "finance", front: "Q", back: "A")
        }
        // Same 4 cards in the same 2 decks as when it was built.
        #expect(!ConceptMapQueries.isStale(map, decks: [finance, marketing], cards: cards))
        // A new card was added.
        let extra = Card(id: "e", deckId: "finance", front: "Q", back: "A")
        #expect(ConceptMapQueries.isStale(map, decks: [finance, marketing], cards: cards + [extra]))
        // Same number of cards, but a new deck replaced one of them.
        let operations = Deck(id: "operations", title: "Operations Management")
        var moved = cards
        moved[2].deckId = "operations"
        #expect(ConceptMapQueries.isStale(map, decks: [finance, marketing, operations], cards: moved))
    }

    @Test func deckFilterHidesOtherCourses() {
        #expect(ConceptMapQueries.isVisible(map.nodes[0], deckFilter: nil))
        #expect(ConceptMapQueries.isVisible(map.nodes[0], deckFilter: ["finance"]))
        #expect(!ConceptMapQueries.isVisible(map.nodes[1], deckFilter: ["finance"]))
    }
}

#if DEBUG
import Testing
import Foundation
@testable import SnapStudy

struct DemoDataTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    func averageMastery(_ deck: DemoData.SimulatedDeck) -> Double {
        let scores = deck.cards.map { ConceptMastery.score(for: $0.card) }
        return scores.reduce(0, +) / Double(scores.count)
    }

    @Test func sameInputGivesSameDemoData() {
        let first = DemoData.simulate(now: now, calendar: utc)
        let second = DemoData.simulate(now: now, calendar: utc)
        #expect(first.flatMap { $0.cards.map(\.card) } == second.flatMap { $0.cards.map(\.card) })
        #expect(first.flatMap { $0.cards.map(\.reviews.count) } == second.flatMap { $0.cards.map(\.reviews.count) })
    }

    @Test func everyReviewIsInThePastAndInOrder() {
        for deck in DemoData.simulate(now: now, calendar: utc) {
            for (_, reviews) in deck.cards {
                #expect(reviews.allSatisfy { $0.date < now })
                #expect(reviews.map(\.date) == reviews.map(\.date).sorted())
            }
        }
    }

    @Test func finalScheduleMatchesReplayingTheScheduler() {
        // Replaying each card's ratings through the real Scheduler gives the same card.
        for deck in DemoData.simulate(now: now, calendar: utc) {
            for (card, reviews) in deck.cards {
                var replay = Card(id: nil, deckId: "", front: card.front, back: card.back)
                replay.dueDate = now
                for review in reviews {
                    replay = Scheduler.review(replay, rating: review.rating, now: review.date, calendar: utc)
                }
                #expect(replay == card)
            }
        }
    }

    @Test func financeIsStrongestAndOperationsWeakest() {
        let decks = DemoData.simulate(now: now, calendar: utc)
        let finance = decks.first { $0.title == "Corporate Finance" }
        let marketing = decks.first { $0.title == "Marketing Strategy" }
        let operations = decks.first { $0.title == "Operations Management" }
        guard let finance, let marketing, let operations else {
            Issue.record("A demo deck is missing")
            return
        }
        #expect(averageMastery(finance) > averageMastery(marketing))
        #expect(averageMastery(marketing) > averageMastery(operations))
    }

    @Test func someCardsAreDueAndSomeAreNew() {
        let cards = DemoData.simulate(now: now, calendar: utc).flatMap { $0.cards.map(\.card) }
        // Due by the end of today, so "Start Review" has something to show in the demo.
        let endOfToday = utc.date(byAdding: .day, value: 1, to: utc.startOfDay(for: now)) ?? now
        #expect(cards.contains { $0.dueDate < endOfToday && $0.lastReviewed != nil })
        #expect(cards.contains { $0.lastReviewed == nil })
    }
}
#endif

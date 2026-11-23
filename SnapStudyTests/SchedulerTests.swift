import Testing
import Foundation
@testable import SnapStudy

struct SchedulerTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    func newCard() -> Card {
        Card(id: nil, deckId: "deck", front: "Q", back: "A")
    }

    @Test func againResetsStreakAndComesBackInTenMinutes() {
        var card = newCard()
        card.reps = 3
        card.interval = 15

        let result = Scheduler.review(card, rating: .again, now: now, calendar: utc)

        #expect(result.reps == 0)
        #expect(result.interval == 0)
        #expect(result.lapses == 1)
        #expect(abs(result.ease - 2.3) < 0.0001)
        #expect(result.dueDate == now.addingTimeInterval(600))
    }

    @Test func goodFollowsOneThenSixThenEase() {
        var card = newCard()
        card = Scheduler.review(card, rating: .good, now: now, calendar: utc)
        #expect(card.interval == 1)
        card = Scheduler.review(card, rating: .good, now: now, calendar: utc)
        #expect(card.interval == 6)
        card = Scheduler.review(card, rating: .good, now: now, calendar: utc)
        #expect(card.interval == 15) // 6 x 2.5
    }

    @Test func easyGrowsFasterThanGood() {
        var card = newCard()
        card = Scheduler.review(card, rating: .good, now: now, calendar: utc)
        card = Scheduler.review(card, rating: .good, now: now, calendar: utc)

        let good = Scheduler.review(card, rating: .good, now: now, calendar: utc)
        let easy = Scheduler.review(card, rating: .easy, now: now, calendar: utc)
        #expect(easy.interval > good.interval)
    }

    @Test func hardLowersEaseButStillMovesForward() {
        var card = newCard()
        card.reps = 2
        card.interval = 6

        let result = Scheduler.review(card, rating: .hard, now: now, calendar: utc)
        #expect(result.ease < 2.5)
        #expect(result.interval > 6)
    }

    @Test func easeNeverDropsBelowFloor() {
        var card = newCard()
        for _ in 0..<20 {
            card = Scheduler.review(card, rating: .again, now: now, calendar: utc)
        }
        #expect(card.ease >= Scheduler.minEase)
    }

    @Test func dueDateLandsAtStartOfTargetDay() {
        let result = Scheduler.review(newCard(), rating: .good, now: now, calendar: utc)
        let expected = utc.date(byAdding: .day, value: 1, to: utc.startOfDay(for: now))
        #expect(result.dueDate == expected)
    }
}

import Testing
import Foundation
@testable import SnapStudy

struct ReviewStatsTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    func review(daysAgo: Int, hours: Double = 0) -> ReviewLog {
        let date = now.addingTimeInterval(-Double(daysAgo) * 86_400 - hours * 3_600)
        return ReviewLog(id: nil, cardId: "card", deckId: "deck", rating: 4, date: date)
    }

    @Test func returnsOneBarPerDayEndingToday() {
        let result = ReviewStats.reviewsPerDay([], days: 7, now: now, calendar: utc)
        #expect(result.count == 7)
        #expect(result.last?.day == utc.startOfDay(for: now))
        #expect(result.allSatisfy { $0.count == 0 })
    }

    @Test func countsReviewsOnTheRightDay() {
        let reviews = [review(daysAgo: 0), review(daysAgo: 0), review(daysAgo: 2)]
        let result = ReviewStats.reviewsPerDay(reviews, days: 7, now: now, calendar: utc)
        #expect(result[6].count == 2)   // today
        #expect(result[5].count == 0)   // yesterday, a gap filled with 0
        #expect(result[4].count == 1)   // two days ago
    }

    @Test func ignoresReviewsOlderThanTheWindow() {
        let result = ReviewStats.reviewsPerDay([review(daysAgo: 10)], days: 7, now: now, calendar: utc)
        #expect(result.map(\.count).reduce(0, +) == 0)
    }
}

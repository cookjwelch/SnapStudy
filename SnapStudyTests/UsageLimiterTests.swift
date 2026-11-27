import Testing
import Foundation
@testable import SnapStudy

struct UsageLimiterTests {
    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, in zone: String = "America/New_York") -> (Date, Calendar) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        let parts = DateComponents(year: year, month: month, day: day, hour: hour)
        return (calendar.date(from: parts) ?? .now, calendar)
    }

    @Test func dayKeyIsPaddedYearMonthDay() {
        let (noon, calendar) = date(2026, 12, 3)
        #expect(UsageRules.dayKey(for: noon, calendar: calendar) == "2026-12-03")
    }

    @Test func dayChangesAtLocalMidnight() {
        let (late, calendar) = date(2026, 12, 3, hour: 23)
        let (early, _) = date(2026, 12, 4, hour: 0)
        #expect(UsageRules.dayKey(for: late, calendar: calendar) == "2026-12-03")
        #expect(UsageRules.dayKey(for: early, calendar: calendar) == "2026-12-04")
    }

    @Test func requestsAreAllowedUpToTheLimit() {
        #expect(UsageRules.isAllowed(used: 0, limit: 15))
        #expect(UsageRules.isAllowed(used: 14, limit: 15))
        #expect(!UsageRules.isAllowed(used: 15, limit: 15))
        #expect(!UsageRules.isAllowed(used: 99, limit: 15))
    }

    @Test func limitsMatchTheBetaPlan() {
        #expect(UsageKind.deckGeneration.limit == 15)
        #expect(UsageKind.conceptMapBuild.limit == 3)
        #expect(UsageKind.coldCallGrade.limit == 150)
    }

    @Test func limitMessageNamesTheLimitAndMidnight() {
        #expect(UsageKind.deckGeneration.limitMessage == "You've hit today's limit of 15 new decks. It resets at midnight.")
    }

    @Test func fieldNamesMatchTheFirestoreRules() {
        #expect(UsageKind.allCases.map(\.rawValue) == ["deckGenerations", "conceptMapBuilds", "coldCallGrades"])
    }
}

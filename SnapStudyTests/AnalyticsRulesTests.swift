import Testing
import Foundation
@testable import SnapStudy

struct AnalyticsRulesTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return calendar
    }

    private func day(_ month: Int, _ day: Int, hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)) ?? .now
    }

    @Test func daysSinceInstallCountsCalendarDays() {
        #expect(AnalyticsRules.daysSinceInstall(installDate: day(12, 1, hour: 23), now: day(12, 1, hour: 23), calendar: calendar) == 0)
        // Late one night to early the next morning is already day 1.
        #expect(AnalyticsRules.daysSinceInstall(installDate: day(12, 1, hour: 23), now: day(12, 2, hour: 1), calendar: calendar) == 1)
        #expect(AnalyticsRules.daysSinceInstall(installDate: day(12, 1, hour: 9), now: day(12, 8, hour: 9), calendar: calendar) == 7)
    }

    @Test func daysSinceInstallIsNeverNegative() {
        #expect(AnalyticsRules.daysSinceInstall(installDate: day(12, 5, hour: 9), now: day(12, 1, hour: 9), calendar: calendar) == 0)
    }

    @Test func activeDayIsLoggedOncePerDay() {
        #expect(AnalyticsRules.shouldLogActiveDay(lastLoggedDay: nil, today: "2026-12-01"))
        #expect(!AnalyticsRules.shouldLogActiveDay(lastLoggedDay: "2026-12-01", today: "2026-12-01"))
        #expect(AnalyticsRules.shouldLogActiveDay(lastLoggedDay: "2026-12-01", today: "2026-12-02"))
    }

    @Test func draftChangesCountEditsAndRemovals() {
        let a = (id: UUID(), front: "Q1", back: "A1")
        let b = (id: UUID(), front: "Q2", back: "A2")
        let c = (id: UUID(), front: "Q3", back: "A3")
        let current = [(id: a.id, front: "Q1 better", back: "A1"), (id: b.id, front: "Q2", back: "A2")]
        let result = AnalyticsRules.draftChanges(original: [a, b, c], current: current)
        #expect(result.edited == 1)
        #expect(result.removed == 1)
    }

    @Test func noChangesMeansZeroEditsAndRemovals() {
        let a = (id: UUID(), front: "Q1", back: "A1")
        let result = AnalyticsRules.draftChanges(original: [a], current: [a])
        #expect(result.edited == 0)
        #expect(result.removed == 0)
    }

    @Test func eventParameterValuesAreFixedWords() {
        #expect(GenerationFailureReason.notEnoughText.rawValue == "not_enough_text")
        #expect(ReviewSource.coldCall.rawValue == "cold_call")
        #expect(ReviewSource.allCases.isEmpty == false)
    }
}

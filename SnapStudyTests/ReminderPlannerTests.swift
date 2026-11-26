import Testing
import Foundation
@testable import SnapStudy

struct ReminderPlannerTests {
    // 1_800_000_000 is 08:00 UTC on a Friday.
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()
    let nineAM = 9 * 60

    /// The start of the day `days` from today, in UTC.
    func dayStart(_ days: Int) -> Date {
        utc.date(byAdding: .day, value: days, to: utc.startOfDay(for: now)) ?? now
    }

    @Test func countsCardsDueByTheReminderTime() {
        // Two cards due today (one overdue), one due tomorrow.
        let dueDates = [now.addingTimeInterval(-3_600), dayStart(0), dayStart(1)]
        let result = ReminderPlanner.plan(dueDates: dueDates, minutesAfterMidnight: nineAM, days: 2, now: now, calendar: utc)

        #expect(result.count == 2)
        #expect(result[0].dueCount == 2)   // today at 9:00
        #expect(result[1].dueCount == 3)   // tomorrow at 9:00, if nothing gets reviewed
        #expect(result[0].date == utc.date(byAdding: .hour, value: 9, to: dayStart(0)))
    }

    @Test func skipsDaysWithNothingDue() {
        // The only card is due in 3 days, so days 0, 1 and 2 get no reminder.
        let result = ReminderPlanner.plan(dueDates: [dayStart(3)], minutesAfterMidnight: nineAM, days: 7, now: now, calendar: utc)
        #expect(result.first?.date == utc.date(byAdding: .hour, value: 9, to: dayStart(3)))
    }

    @Test func reminderTimeAlreadyPassedStartsTomorrow() {
        // It's 8:00, so a 7:00 reminder for today is in the past.
        let result = ReminderPlanner.plan(dueDates: [dayStart(0)], minutesAfterMidnight: 7 * 60, days: 2, now: now, calendar: utc)
        #expect(result.count == 1)
        #expect(result[0].date == utc.date(byAdding: .hour, value: 7, to: dayStart(1)))
    }

    @Test func noCardsMeansNoReminders() {
        let result = ReminderPlanner.plan(dueDates: [], minutesAfterMidnight: nineAM, now: now, calendar: utc)
        #expect(result.isEmpty)
    }
}

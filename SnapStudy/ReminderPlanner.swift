import Foundation

/// One reminder to schedule: when it fires and how many cards will be due then.
struct PlannedReminder: Equatable {
    let date: Date
    let dueCount: Int
}

/// Works out the daily reminders ahead of time.
/// A local notification can't run code when it fires, but every card's due date
/// is already known, so we can count in advance how many cards will be due at the
/// reminder time on each upcoming day.
/// Like the Scheduler, this is a pure function with `now` and `calendar` parameters.
enum ReminderPlanner {

    /// - Parameters:
    ///   - dueDates: the due date of every card.
    ///   - minutesAfterMidnight: the reminder time, for example 540 for 9:00 AM.
    ///   - days: how many days ahead to plan, starting today.
    /// - Returns: one reminder per day that has cards due, oldest first.
    ///   Days with nothing due and times that have already passed are skipped.
    static func plan(
        dueDates: [Date],
        minutesAfterMidnight: Int,
        days: Int = 7,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [PlannedReminder] {
        let today = calendar.startOfDay(for: now)

        return (0..<days).compactMap { offset in
            guard
                let day = calendar.date(byAdding: .day, value: offset, to: today),
                let fireDate = calendar.date(byAdding: .minute, value: minutesAfterMidnight, to: day),
                fireDate > now
            else { return nil }

            // Cards due at or before the reminder time, including overdue ones.
            let dueCount = dueDates.filter { $0 <= fireDate }.count
            guard dueCount > 0 else { return nil }
            return PlannedReminder(date: fireDate, dueCount: dueCount)
        }
    }
}

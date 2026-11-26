import Foundation

/// One bar in the reviews-per-day chart.
struct DayCount: Identifiable, Equatable {
    let day: Date      // start of the day
    let count: Int
    var id: Date { day }
}

/// Turns the review log into chart data.
/// Like the Scheduler, this is a pure function with `now` and `calendar`
/// parameters, so it can be unit tested without Firebase.
enum ReviewStats {

    /// Review counts for the last `days` days, oldest first and ending today.
    /// Days with no reviews are included with a count of 0, so the chart has no gaps.
    static func reviewsPerDay(
        _ reviews: [ReviewLog],
        days: Int = 7,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [DayCount] {
        let today = calendar.startOfDay(for: now)

        // Group the reviews by the calendar day they happened on.
        var countsByDay: [Date: Int] = [:]
        for review in reviews {
            countsByDay[calendar.startOfDay(for: review.date), default: 0] += 1
        }

        // Walk back from today, filling in 0 for days without reviews.
        return (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return DayCount(day: day, count: countsByDay[day] ?? 0)
        }
    }
}

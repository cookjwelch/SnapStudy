import Foundation

/// How well the user remembered a card. Raw values are SM-2 quality scores.
enum Rating: Int, CaseIterable, Identifiable {
    case again = 0
    case hard = 3
    case good = 4
    case easy = 5

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .again: "Again"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }
}

/// A modified SM-2 spaced-repetition scheduler (the algorithm family behind Anki).
///
/// Rules:
/// - Again resets the streak, lowers ease by 0.2, and brings the card back in 10 minutes.
/// - The first success schedules 1 day (3 if Easy). The second schedules 6 days
///   (3 if Hard, 8 if Easy).
/// - After that the interval grows by a multiplier. Hard = 1.2x, Good = ease, Easy = ease x 1.3.
/// - Ease changes with the standard SM-2 formula and never drops below 1.3.
/// - Cards become due at the start of the target day, so they show up that morning.
///
/// This is a pure function with no Firebase or UI code, so it is easy to unit test.
enum Scheduler {
    static let minEase = 1.3
    static let relearnDelay: TimeInterval = 10 * 60

    static func review(
        _ card: Card,
        rating: Rating,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Card {
        var c = card
        c.lastReviewed = now

        if rating == .again {
            c.reps = 0
            c.lapses += 1
            c.interval = 0
            c.ease = max(minEase, c.ease - 0.2)
            c.dueDate = now.addingTimeInterval(relearnDelay)
            return c
        }

        // Standard SM-2 ease update. Hard lowers it, Good keeps it, Easy raises it.
        let q = Double(rating.rawValue)
        c.ease = max(minEase, c.ease + 0.1 - (5 - q) * (0.08 + (5 - q) * 0.02))
        c.reps += 1

        switch c.reps {
        case 1:
            c.interval = rating == .easy ? 3 : 1
        case 2:
            c.interval = switch rating {
            case .hard: 3
            case .easy: 8
            default: 6
            }
        default:
            let current = Double(max(c.interval, 1))
            let multiplier: Double = switch rating {
            case .hard: 1.2
            case .good: c.ease
            case .easy: c.ease * 1.3
            case .again: 0
            }
            // Always move forward at least one day.
            c.interval = max(c.interval + 1, Int((current * multiplier).rounded()))
        }

        let startOfToday = calendar.startOfDay(for: now)
        c.dueDate = calendar.date(byAdding: .day, value: c.interval, to: startOfToday)
            ?? now.addingTimeInterval(Double(c.interval) * 86_400)
        return c
    }

    /// Short label for the rating buttons, e.g. "10 min" or "6 days".
    static func previewLabel(for card: Card, rating: Rating) -> String {
        if rating == .again { return "10 min" }
        let days = review(card, rating: rating).interval
        return days == 1 ? "1 day" : "\(days) days"
    }
}

import Foundation

/// How well a concept is known, which decides its color on the map.
enum MasteryLevel: Equatable {
    case unstudied   // gray: none of its cards reviewed yet
    case weak        // red
    case learning    // orange
    case strong      // green
}

/// Mastery per concept, computed live from the cards' schedules.
/// Pure Swift with no SwiftUI or Firebase, so it is easy to unit test.
enum ConceptMastery {
    /// Matches the app's Mastered stage, which starts at a 21 day interval.
    static let masteredInterval = 21.0

    /// 0 for a card never reviewed, otherwise its interval as a share of 21 days, up to 1.
    static func score(for card: Card) -> Double {
        guard card.lastReviewed != nil else { return 0 }
        return min(1, Double(card.interval) / masteredInterval)
    }

    /// The average score of the concept's cards, or nil when none of them has been
    /// reviewed yet (or all of them were deleted).
    static func mastery(of cardIds: [String], in cardsById: [String: Card]) -> Double? {
        let cards = cardIds.compactMap { cardsById[$0] }
        guard cards.contains(where: { $0.lastReviewed != nil }) else { return nil }
        return cards.map { score(for: $0) }.reduce(0, +) / Double(cards.count)
    }

    static func level(for mastery: Double?) -> MasteryLevel {
        guard let mastery else { return .unstudied }
        if mastery < 0.34 { return .weak }
        if mastery < 0.67 { return .learning }
        return .strong
    }
}

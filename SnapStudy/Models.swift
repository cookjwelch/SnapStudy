import Foundation
import FirebaseFirestore

/// A set of flashcards made from one batch of scanned pages.
/// Stored at users/{uid}/decks/{deckId}
struct Deck: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var title: String
    var createdAt: Date = .now
    var sourcePageCount: Int = 0
}

/// One flashcard plus its spaced-repetition state.
/// Stored at users/{uid}/cards/{cardId} (flat, with deckId, so "due today"
/// across every deck is one simple query).
struct Card: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var deckId: String
    var front: String
    var back: String

    // Spaced-repetition state, updated only by Scheduler.review
    var ease: Double = 2.5        // how easy this card is for you (floor 1.3)
    var interval: Int = 0         // days until the next review
    var reps: Int = 0             // successful reviews in a row
    var lapses: Int = 0           // times you pressed Again
    var dueDate: Date = .now
    var lastReviewed: Date?

    var isDue: Bool { dueDate <= .now }

    enum Stage: String, CaseIterable {
        case new = "New"
        case learning = "Learning"
        case mastered = "Mastered"
    }

    /// Mastered = you can go three weeks or more without seeing it.
    var stage: Stage {
        if lastReviewed == nil { return .new }
        return interval >= 21 ? .mastered : .learning
    }
}

/// A card the AI generated that the user hasn't saved yet.
/// `id` is local only, so it is left out of the JSON.
struct DraftCard: Identifiable, Codable, Hashable {
    var id = UUID()
    var front: String
    var back: String

    enum CodingKeys: String, CodingKey {
        case front, back
    }
}

/// The JSON shape the AI returns.
struct GeneratedDeck: Codable {
    var title: String
    var cards: [DraftCard]
}

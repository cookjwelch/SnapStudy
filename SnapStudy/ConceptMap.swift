import Foundation

/// One key idea found across the user's decks.
struct ConceptNode: Codable, Hashable, Identifiable {
    var id: String            // local id like "k12", stable within one map
    var name: String          // 1 to 4 words
    var summary: String       // one sentence
    var cardIds: [String]     // Firestore card ids
    var deckIds: [String]     // decks those cards come from
}

/// A relationship between two concepts, read from "from" to "to".
struct ConceptLink: Codable, Hashable {
    var from: String          // ConceptNode.id
    var to: String
    var label: String         // short verb phrase, e.g. "is used to calculate"
}

/// The whole concept map. Stored as one document at users/{uid}/conceptMaps/current.
struct ConceptMap: Codable {
    var builtAt: Date
    var cardCountAtBuild: Int
    var deckIdsAtBuild: [String]
    var nodes: [ConceptNode]
    var links: [ConceptLink]
}

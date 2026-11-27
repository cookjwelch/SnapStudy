import Foundation

/// Questions the concept map screens ask about the map: who is connected to whom,
/// which cards to study, and which concepts are weakest.
/// Pure Swift with no SwiftUI or Firebase, so it is easy to unit test.
enum ConceptMapQueries {

    /// A connected concept and how it is connected.
    struct Neighbor: Equatable {
        let id: String
        let label: String
        /// True when the link reads "this concept [label] neighbor".
        let outgoing: Bool
    }

    static func neighbors(of id: String, in map: ConceptMap) -> [Neighbor] {
        map.links.compactMap { link in
            if link.from == id { return Neighbor(id: link.to, label: link.label, outgoing: true) }
            if link.to == id { return Neighbor(id: link.from, label: link.label, outgoing: false) }
            return nil
        }
    }

    /// The concept's own cards followed by its neighbors' cards, without repeats.
    static func clusterCardIds(of id: String, in map: ConceptMap) -> [String] {
        let ids = [id] + neighbors(of: id, in: map).map(\.id)
        let nodes = Dictionary(uniqueKeysWithValues: map.nodes.map { ($0.id, $0) })
        var seen = Set<String>()
        return ids.flatMap { nodes[$0]?.cardIds ?? [] }.filter { seen.insert($0).inserted }
    }

    /// What to study for a set of cards: the due ones, oldest due first. If none are
    /// due, every card in practice mode, so studying never changes the schedule early.
    static func studyPlan(cardIds: [String], cardsById: [String: Card], now: Date = .now)
        -> (cards: [Card], isPractice: Bool) {
        let cards = cardIds.compactMap { cardsById[$0] }
        let due = cards.filter { $0.dueDate <= now }.sorted { $0.dueDate < $1.dueDate }
        return due.isEmpty ? (cards, true) : (due, false)
    }

    /// Every concept with its mastery: studied concepts weakest first, then the
    /// ones not studied yet. Ties are broken by name so the order never jumps around.
    static func weakestFirst(_ map: ConceptMap, cardsById: [String: Card])
        -> [(node: ConceptNode, mastery: Double?)] {
        map.nodes
            .map { ($0, ConceptMastery.mastery(of: $0.cardIds, in: cardsById)) }
            .sorted { a, b in
                switch (a.1, b.1) {
                case let (scoreA?, scoreB?) where scoreA != scoreB: return scoreA < scoreB
                case (.some, nil): return true
                case (nil, .some): return false
                default: return a.0.name < b.0.name
                }
            }
    }

    /// True when cards or decks changed since the map was built, so it may be out of
    /// date. The app only shows a banner; it never rebuilds on its own.
    static func isStale(_ map: ConceptMap, decks: [Deck], cards: [Card]) -> Bool {
        let deckIdsWithCards = Set(cards.map(\.deckId))
        let currentDecks = Set(decks.compactMap(\.id).filter { deckIdsWithCards.contains($0) })
        return cards.count != map.cardCountAtBuild || currentDecks != Set(map.deckIdsAtBuild)
    }

    /// With a deck filter on, only concepts from the chosen decks stay visible.
    static func isVisible(_ node: ConceptNode, deckFilter: Set<String>?) -> Bool {
        guard let deckFilter else { return true }
        return !deckFilter.isDisjoint(with: node.deckIds)
    }
}

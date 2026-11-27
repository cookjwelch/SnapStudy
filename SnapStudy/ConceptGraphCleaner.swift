import Foundation

/// A concept as Pass 1 returns it, before it gets a local id.
/// `cardAliases` are short names like "c3" that stand in for Firestore card ids.
struct ExtractedConcept: Equatable {
    var name: String
    var summary: String
    var cardAliases: [String]
}

/// "Merge the concepts in `from` into `into`", as Pass 2 returns it.
struct ConceptMerge: Equatable {
    var into: String
    var from: [String]
}

/// Turns the AI's raw answers into a clean, consistent graph.
/// AI output can contain made-up ids, duplicates and loops, so every rule here
/// is plain Swift with no Firebase or SwiftUI, and is unit tested.
enum ConceptGraphCleaner {
    static let maxLinksPerNode = 6
    static let maxLinks = 200
    static let maxNodes = 120
    /// Label for a cross-course merge that was turned into a link.
    static let sameIdeaLabel = "is the same idea as"

    // MARK: - After Pass 1

    /// Numbers the concepts k1, k2, ..., turns card aliases back into Firestore ids,
    /// drops aliases the AI made up, and drops concepts left with no cards.
    /// - Parameter decks: per deck, its id, the concepts found, and its alias table ("c1" to card id).
    static func assembleNodes(
        _ decks: [(deckId: String, concepts: [ExtractedConcept], aliases: [String: String])]
    ) -> [ConceptNode] {
        var nodes: [ConceptNode] = []
        for deck in decks {
            for concept in deck.concepts {
                var cardIds: [String] = []
                for alias in concept.cardAliases {
                    let key = alias.trimmingCharacters(in: .whitespaces).lowercased()
                    if let cardId = deck.aliases[key], !cardIds.contains(cardId) {
                        cardIds.append(cardId)
                    }
                }
                let name = concept.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cardIds.isEmpty, !name.isEmpty else { continue }
                nodes.append(ConceptNode(
                    id: "k\(nodes.count + 1)",
                    name: name,
                    summary: concept.summary.trimmingCharacters(in: .whitespacesAndNewlines),
                    cardIds: cardIds,
                    deckIds: [deck.deckId]
                ))
            }
        }
        return nodes
    }

    // MARK: - After Pass 2

    /// Applies merges, cleans the links, and enforces the size limits.
    static func clean(nodes: [ConceptNode], merges: [ConceptMerge], links: [ConceptLink])
        -> (nodes: [ConceptNode], links: [ConceptLink]) {
        let knownIds = Set(nodes.map(\.id))

        // 1. Merges. Each merge group is tracked by its "root" concept (union-find).
        //    Merging a concept into its own group is skipped, so loops can't happen.
        var parent: [String: String] = [:]
        func root(_ id: String) -> String {
            var current = id
            while let next = parent[current] { current = next }
            return current
        }
        //    Merges only happen within a deck. When the AI merges the same idea across
        //    two different courses, it becomes a link instead, because those
        //    cross-course connections are the most valuable part of the map.
        let decksOf = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, Set($0.deckIds)) })
        var sameIdeaLinks: [ConceptLink] = []
        for merge in merges where knownIds.contains(merge.into) {
            for fromId in merge.from where knownIds.contains(fromId) && fromId != merge.into {
                if (decksOf[fromId] ?? []).isDisjoint(with: decksOf[merge.into] ?? []) {
                    sameIdeaLinks.append(ConceptLink(from: fromId, to: merge.into, label: sameIdeaLabel))
                    continue
                }
                let fromRoot = root(fromId)
                let intoRoot = root(merge.into)
                if fromRoot != intoRoot { parent[fromRoot] = intoRoot }
            }
        }

        // The root keeps its name and summary and collects everyone's cards and decks.
        var merged: [String: ConceptNode] = [:]
        var rootOrder: [String] = []
        for node in nodes where root(node.id) == node.id {
            merged[node.id] = node
            rootOrder.append(node.id)
        }
        for node in nodes where root(node.id) != node.id {
            let target = root(node.id)
            for cardId in node.cardIds where !(merged[target]?.cardIds.contains(cardId) ?? true) {
                merged[target]?.cardIds.append(cardId)
            }
            for deckId in node.deckIds where !(merged[target]?.deckIds.contains(deckId) ?? true) {
                merged[target]?.deckIds.append(deckId)
            }
        }
        var cleanNodes = rootOrder.compactMap { merged[$0] }

        // 2. Cap the map at maxNodes, dropping the concepts with the fewest cards.
        //    (Done before the link caps so no link budget is spent on dropped nodes.)
        if cleanNodes.count > maxNodes {
            let keep = Set(cleanNodes
                .enumerated()
                .sorted { ($0.element.cardIds.count, -$0.offset) > ($1.element.cardIds.count, -$1.offset) }
                .prefix(maxNodes)
                .map(\.element.id))
            cleanNodes = cleanNodes.filter { keep.contains($0.id) }
        }
        let keptIds = Set(cleanNodes.map(\.id))
        let decksById = Dictionary(uniqueKeysWithValues: cleanNodes.map { ($0.id, Set($0.deckIds)) })

        // 3. Links: point them at merge roots, then drop unknown ids, self-links
        //    and duplicates (A to B and B to A count as the same link; the first wins).
        //    Same-idea links from cross-course merges go first.
        var seenPairs = Set<[String]>()
        var candidates: [ConceptLink] = []
        for link in sameIdeaLinks + links where knownIds.contains(link.from) && knownIds.contains(link.to) {
            let from = root(link.from)
            let to = root(link.to)
            guard from != to, keptIds.contains(from), keptIds.contains(to) else { continue }
            let pair = [from, to].sorted()
            guard seenPairs.insert(pair).inserted else { continue }
            candidates.append(ConceptLink(from: from, to: to, label: link.label.trimmingCharacters(in: .whitespacesAndNewlines)))
        }

        // 4. Caps: at most maxLinksPerNode per concept and maxLinks overall,
        //    keeping links between different decks (cross-course) first.
        func isCrossCourse(_ link: ConceptLink) -> Bool {
            (decksById[link.from] ?? []).isDisjoint(with: decksById[link.to] ?? [])
        }
        let ordered = candidates.filter(isCrossCourse) + candidates.filter { !isCrossCourse($0) }
        var degree: [String: Int] = [:]
        var cleanLinks: [ConceptLink] = []
        for link in ordered where cleanLinks.count < maxLinks {
            guard degree[link.from, default: 0] < maxLinksPerNode,
                  degree[link.to, default: 0] < maxLinksPerNode else { continue }
            degree[link.from, default: 0] += 1
            degree[link.to, default: 0] += 1
            cleanLinks.append(link)
        }

        return (cleanNodes, cleanLinks)
    }

    /// True when two concepts share no decks, meaning the link connects different courses.
    static func isCrossCourse(_ link: ConceptLink, in nodes: [ConceptNode]) -> Bool {
        guard let from = nodes.first(where: { $0.id == link.from }),
              let to = nodes.first(where: { $0.id == link.to }) else { return false }
        return Set(from.deckIds).isDisjoint(with: to.deckIds)
    }
}

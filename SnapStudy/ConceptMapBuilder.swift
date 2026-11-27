import Foundation
import FirebaseAILogic

enum ConceptMapError: LocalizedError {
    case notEnoughMaterial
    case noConcepts
    case serviceUnavailable

    var errorDescription: String? {
        switch self {
        case .notEnoughMaterial:
            "A concept map needs at least \(ConceptMapBuilder.minDecks) decks and \(ConceptMapBuilder.minCards) cards. Make a few more decks first."
        case .noConcepts:
            "The AI couldn't find clear concepts in your decks. Please try again."
        case .serviceUnavailable:
            "Couldn't reach the AI service right now. Please try again in a moment."
        }
    }
}

/// Builds the concept map from the user's decks in two AI passes.
/// Pass 1 reads each deck and lists its core concepts. Pass 2 sees only the
/// concept list, merges duplicates, and proposes links between concepts,
/// especially links between different courses. ConceptGraphCleaner tidies the result.
enum ConceptMapBuilder {
    static let minDecks = 2
    static let minCards = 10
    /// Decks read at the same time in Pass 1, to stay under Gemini's rate limits.
    static let maxConcurrentDecks = 3
    /// Keeps a single Pass 1 request a reasonable size.
    static let maxCardsPerDeck = 150

    enum Progress {
        case readingDecks(Int)
        case connecting
    }

    static func build(
        decks: [Deck],
        cards: [Card],
        progress: (Progress) -> Void
    ) async throws -> ConceptMap {
        // Only decks that have cards, in a stable order so ids come out the same way.
        let cardsByDeck = Dictionary(grouping: cards.filter { $0.id != nil }, by: \.deckId)
        let usableDecks = decks.filter { deck in
            guard let id = deck.id else { return false }
            return !(cardsByDeck[id] ?? []).isEmpty
        }
        let cardCount = usableDecks.reduce(0) { $0 + (cardsByDeck[$1.id ?? ""]?.count ?? 0) }
        guard usableDecks.count >= minDecks, cardCount >= minCards else {
            throw ConceptMapError.notEnoughMaterial
        }

        // One build counts once, even though it makes several requests.
        try await UsageLimiter.consume(.conceptMapBuild)

        // Pass 1: one request per deck, at most a few at a time.
        progress(.readingDecks(usableDecks.count))
        let inputs: [DeckInput] = usableDecks.compactMap { deck in
            guard let deckId = deck.id else { return nil }
            return DeckInput(deckId: deckId, title: deck.title,
                             cards: Array((cardsByDeck[deckId] ?? []).prefix(maxCardsPerDeck)))
        }
        let extracted = try await extractConcepts(from: inputs)
        let nodes = ConceptGraphCleaner.assembleNodes(extracted)
        guard !nodes.isEmpty else { throw ConceptMapError.noConcepts }

        // Pass 2: merge duplicates and propose links, from the concept list only.
        progress(.connecting)
        let titles = Dictionary(uniqueKeysWithValues: inputs.map { ($0.deckId, $0.title) })
        let answer = try await connect(nodes, deckTitles: titles)
        let cleaned = ConceptGraphCleaner.clean(
            nodes: nodes,
            merges: answer.merges.map { ConceptMerge(into: $0.into, from: $0.from) },
            links: answer.links.map { ConceptLink(from: $0.from, to: $0.to, label: $0.label) }
        )

        return ConceptMap(
            builtAt: .now,
            cardCountAtBuild: cards.count,
            deckIdsAtBuild: inputs.map(\.deckId).sorted(),
            nodes: cleaned.nodes,
            links: cleaned.links
        )
    }

    // MARK: - Pass 1

    private struct DeckInput {
        let deckId: String
        let title: String
        let cards: [Card]
    }

    private struct Pass1Answer: Decodable {
        struct Concept: Decodable {
            let name: String
            let summary: String
            let cardIds: [String]
        }
        let concepts: [Concept]
    }

    private static let pass1Schema = Schema.object(properties: [
        "concepts": .array(items: .object(properties: [
            "name": .string(),
            "summary": .string(),
            "cardIds": .array(items: .string()),
        ])),
    ])

    /// Runs Pass 1 for every deck with at most `maxConcurrentDecks` requests in flight.
    /// A deck that fails is skipped, as long as at least `minDecks` decks succeed.
    private static func extractConcepts(from inputs: [DeckInput])
        async throws -> [(deckId: String, concepts: [ExtractedConcept], aliases: [String: String])] {
        // Prepare every prompt up front. Short aliases (c1, c2, ...) stand in for
        // long Firestore ids to save tokens; the alias table maps them back later.
        let jobs: [(prompt: String, aliases: [String: String])] = inputs.map { input in
            var aliases: [String: String] = [:]
            var lines: [String] = []
            for (offset, card) in input.cards.enumerated() {
                guard let cardId = card.id else { continue }
                let alias = "c\(offset + 1)"
                aliases[alias] = cardId
                lines.append("\(alias): \(oneLine(card.front)) / \(oneLine(card.back))")
            }
            return (pass1Prompt(deckTitle: input.title, cardLines: lines), aliases)
        }
        let prompts = jobs.map(\.prompt)

        var found: [Int: [ExtractedConcept]] = [:]
        await withTaskGroup(of: (Int, [ExtractedConcept]?).self) { group in
            var nextIndex = 0
            // Start a few requests, then start the next one each time one finishes.
            for _ in 0..<min(maxConcurrentDecks, prompts.count) {
                let index = nextIndex
                group.addTask { (index, await runPass1(prompts[index])) }
                nextIndex += 1
            }
            while let (index, concepts) = await group.next() {
                found[index] = concepts
                if nextIndex < prompts.count {
                    let next = nextIndex
                    group.addTask { (next, await runPass1(prompts[next])) }
                    nextIndex += 1
                }
            }
        }

        // Back in the original deck order, so concept ids are stable. Failed decks are skipped.
        let results = inputs.indices.compactMap { index -> (deckId: String, concepts: [ExtractedConcept], aliases: [String: String])? in
            guard let concepts = found[index] ?? nil else {
                print("😡 ERROR: Skipping deck \"\(inputs[index].title)\" in the concept map, its request failed")
                return nil
            }
            return (deckId: inputs[index].deckId, concepts: concepts, aliases: jobs[index].aliases)
        }
        guard results.count >= minDecks else { throw ConceptMapError.serviceUnavailable }
        return results
    }

    /// One Pass 1 request. Returns nil if it failed, so the deck can be skipped.
    private static func runPass1(_ prompt: String) async -> [ExtractedConcept]? {
        do {
            let answer = try await request(prompt, schema: pass1Schema, as: Pass1Answer.self)
            return answer.concepts.map {
                ExtractedConcept(name: $0.name, summary: $0.summary, cardAliases: $0.cardIds)
            }
        } catch {
            return nil
        }
    }

    private static func pass1Prompt(deckTitle: String, cardLines: [String]) -> String {
        """
        These flashcards come from one course deck titled "\(deckTitle)".
        Identify the 4 to 10 core concepts the deck teaches.
        - "name" is 1 to 4 words in Title Case.
        - "summary" is one sentence of 20 words or fewer.
        - "cardIds" lists the ids of every card that tests this concept. A card may belong to more than one concept. Use only ids from the list below.
        - Prefer concepts a student would study as a unit, not single facts.

        Cards:
        \(cardLines.joined(separator: "\n"))
        """
    }

    // MARK: - Pass 2

    private struct Pass2Answer: Decodable {
        struct Merge: Decodable {
            let into: String
            let from: [String]
        }
        struct Link: Decodable {
            let from: String
            let to: String
            let label: String
        }
        let merges: [Merge]
        let links: [Link]
    }

    private static let pass2Schema = Schema.object(properties: [
        "merges": .array(items: .object(properties: [
            "into": .string(),
            "from": .array(items: .string()),
        ])),
        "links": .array(items: .object(properties: [
            "from": .string(),
            "to": .string(),
            "label": .string(),
        ])),
    ])

    private static func connect(_ nodes: [ConceptNode], deckTitles: [String: String]) async throws -> Pass2Answer {
        let lines = nodes.map { node in
            let deck = node.deckIds.first.flatMap { deckTitles[$0] } ?? "Unknown deck"
            return "\(node.id) | \(node.name) | \(deck) | \(oneLine(node.summary))"
        }
        let prompt = """
        These concepts come from several course decks of one MBA student.
        1. Merge concepts that are the same idea ONLY when they come from the SAME deck. Keep the clearest one as "into". Never merge concepts from different decks.
        2. Propose links between related concepts. Use meaningful relationships such as "is a type of", "is used to calculate", "depends on", "contrasts with", "drives", "is measured by".
        3. Links between concepts from DIFFERENT decks are the most valuable. Include every genuine one, but never invent a weak connection. When two decks cover the same idea, link them with a specific relationship, or with "is the same idea as" if nothing more specific fits. Look especially for ideas that one course teaches and another course applies (for example a formula from one course used to make a decision in another).
        - Each concept should have 1 to 5 links.
        - "label" is a 2 to 5 word verb phrase that reads from "from" to "to".
        - Use only the ids listed.

        Concepts:
        \(lines.joined(separator: "\n"))
        """
        return try await request(prompt, schema: pass2Schema, as: Pass2Answer.self)
    }

    // MARK: - Shared

    /// One structured-output request, trying the main model and then the backup model,
    /// the same way CardGenerator does.
    private static func request<Answer: Decodable>(
        _ prompt: String, schema: Schema, as type: Answer.Type
    ) async throws -> Answer {
        for modelName in [CardGenerator.modelName, CardGenerator.backupModelName] {
            do {
                let model = AIClient.shared.generativeModel(
                    modelName: modelName,
                    generationConfig: GenerationConfig(responseMIMEType: "application/json", responseSchema: schema),
                    requestOptions: RequestOptions(timeout: CardGenerator.requestTimeout)
                )
                let response = try await model.generateContent(prompt)
                guard let text = response.text else { continue }
                return try JSONDecoder().decode(Answer.self, from: Data(text.utf8))
            } catch {
                print("😡 ERROR: \(error) in a concept map request with \(modelName)")
            }
        }
        throw ConceptMapError.serviceUnavailable
    }

    /// Flattens card text to one line so each card stays on its own line in the prompt.
    private static func oneLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
    }
}

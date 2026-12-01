import Foundation

/// How the professor judged a spoken answer.
enum ColdCallVerdict: String, Codable, CaseIterable {
    case correct
    case partial
    case incorrect
    case vague
}

/// One graded answer: the verdict, the rating it turns into for the scheduler,
/// what the professor says back, and an optional probing question.
struct ColdCallGrade: Equatable {
    var verdict: ColdCallVerdict
    var rating: Rating
    var feedback: String
    var followUp: String
}

/// The rules that turn the AI's grade into a fair rating for the existing scheduler.
/// The AI suggests; these rules decide. Pure Swift, unit tested.
enum ColdCallPolicy {

    /// Answers that mean "I give up". They skip the AI call entirely.
    static let giveUpPhrases = ["i don't know", "i dont know", "i do not know", "no idea"]
    static let skipWords: Set<String> = ["pass", "skip"]

    /// True for an empty answer or one that just gives up.
    static func isGiveUp(_ transcript: String) -> Bool {
        let cleaned = transcript.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.letters.union(.whitespaces).union(CharacterSet(charactersIn: "'")).inverted)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return true }
        if skipWords.contains(cleaned) { return true }
        // Short answers built around a give-up phrase, like "um, I don't know".
        let wordCount = cleaned.split(separator: " ").count
        return wordCount <= 6 && giveUpPhrases.contains { cleaned.contains($0) }
    }

    /// The grade for a give-up: Again, and the professor reads the reference answer.
    static func giveUpGrade(referenceAnswer: String) -> ColdCallGrade {
        ColdCallGrade(verdict: .incorrect, rating: .again,
                      feedback: "No problem. The answer is: \(referenceAnswer)", followUp: "")
    }

    /// Applies the rules to the AI's grade:
    /// - at most one follow-up per card, so a second one is ignored;
    /// - "incorrect" always becomes Again;
    /// - a card that needed a follow-up is rated Hard at best;
    /// - "partial" with Good or Easy is lowered to Hard.
    static func finalize(_ raw: ColdCallGrade, followUpAlreadyAsked: Bool) -> ColdCallGrade {
        var grade = raw
        grade.followUp = grade.followUp.trimmingCharacters(in: .whitespacesAndNewlines)
        if followUpAlreadyAsked { grade.followUp = "" }

        if grade.verdict == .incorrect {
            grade.rating = .again
        } else if followUpAlreadyAsked || grade.verdict == .partial {
            grade.rating = atMostHard(grade.rating)
        }
        return grade
    }

    /// True when the professor should push back with the follow-up question.
    static func shouldAskFollowUp(_ grade: ColdCallGrade, followUpAlreadyAsked: Bool) -> Bool {
        !followUpAlreadyAsked
            && (grade.verdict == .partial || grade.verdict == .vague)
            && !grade.followUp.isEmpty
    }

    /// The cards for one cold call: due cards first (oldest first), then the
    /// cards with the lowest mastery, with no duplicates.
    static func queue(from cards: [Card], length: Int, now: Date = .now) -> [Card] {
        let due = cards.filter { $0.dueDate <= now }.sorted { $0.dueDate < $1.dueDate }
        let rest = cards.filter { $0.dueDate > now }
            .sorted { ConceptMastery.score(for: $0) < ConceptMastery.score(for: $1) }
        var seen = Set<String>()
        var queue: [Card] = []
        for card in due + rest where queue.count < length {
            if seen.insert(card.id ?? card.front).inserted { queue.append(card) }
        }
        return queue
    }

    /// A concept's own cards first, then its neighbors' cards to fill the session.
    static func queue(from primary: [Card], fillingWith extra: [Card], length: Int, now: Date = .now) -> [Card] {
        let first = queue(from: primary, length: length, now: now)
        let used = Set(first.map { $0.id ?? $0.front })
        let rest = extra.filter { !used.contains($0.id ?? $0.front) }
        return first + queue(from: rest, length: length - first.count, now: now)
    }

    /// The badge under the feedback, from Scheduler.previewLabel ("6 days" or "10 min").
    static func scheduleBadge(for label: String) -> String {
        "Back in " + label.replacingOccurrences(of: " min", with: " minutes")
    }

    /// Key terms from the card's answer (and the concept name, first) that help
    /// speech recognition with jargon. Short and very common words are skipped.
    static func recognitionHints(answer: String, concept: String? = nil, limit: Int = 20) -> [String] {
        var hints: [String] = []
        if let concept, !concept.isEmpty { hints.append(concept) }
        let words = answer.components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "-")).inverted)
        for word in words where hints.count < limit {
            guard word.count >= 5, !commonWords.contains(word.lowercased()),
                  !hints.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) else { continue }
            hints.append(word)
        }
        return hints
    }

    private static let commonWords: Set<String> = [
        "about", "after", "again", "being", "because", "between", "could", "every", "other", "should",
        "their", "there", "these", "those", "through", "under", "until", "where", "which", "while",
        "within", "without", "would", "always", "never", "often", "something", "things", "means",
        "really", "rather", "using", "makes", "doing", "going",
    ]

    // MARK: Asking each card a new way

    /// How many past wordings each card remembers, so the next session avoids them.
    static let rememberedQuestions = 3
    /// "Ask it another way" works at most this many times per card.
    static let maxRewordsPerCard = 2

    /// Adds the wording just asked to a card's history. Blank text and repeats are
    /// ignored (a repeat moves to the end), and only the newest few are kept.
    static func remembering(_ question: String, in history: [String]?) -> [String] {
        let asked = question.trimmingCharacters(in: .whitespacesAndNewlines)
        var kept = history ?? []
        guard !asked.isEmpty else { return kept }
        kept.removeAll { $0.caseInsensitiveCompare(asked) == .orderedSame }
        kept.append(asked)
        return Array(kept.suffix(rememberedQuestions))
    }

    /// What to ask when Gemini can't reword the card: the last natural wording that
    /// doesn't give the answer away, otherwise the card exactly as written.
    static func fallbackQuestion(for card: Card) -> String {
        card.recentQuestions?.last { !leaksAnswer($0, question: card.front, answer: card.back) } ?? card.front
    }

    /// True when a reworded question gives part of the answer away: it uses a key word
    /// from the card's answer that the original question didn't already contain. Key
    /// words have 5 or more letters and aren't common words, and they match on their
    /// first 5 letters, so "inventories" counts as "inventory". The AI is told not to
    /// hint; this check makes sure, because a playful tone can slip a clue in.
    static func leaksAnswer(_ wording: String, question: String, answer: String) -> Bool {
        let giveaways = keyStems(answer).subtracting(keyStems(question))
        return !giveaways.isDisjoint(with: keyStems(wording))
    }

    private static func keyStems(_ text: String) -> Set<String> {
        Set(text.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 5 && !commonWords.contains($0) }
            .map { String($0.prefix(5)) })
    }

    private static func atMostHard(_ rating: Rating) -> Rating {
        rating.rawValue > Rating.hard.rawValue ? .hard : rating
    }
}

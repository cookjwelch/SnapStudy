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

    /// The sentence that ends the feedback, using Scheduler.previewLabel ("6 days" or "10 min").
    static func scheduleSentence(for label: String) -> String {
        let spoken = label.replacingOccurrences(of: " min", with: " minutes")
        return "That one comes back in \(spoken)."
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
        "within", "without", "would",
    ]

    private static func atMostHard(_ rating: Rating) -> Rating {
        rating.rawValue > Rating.hard.rawValue ? .hard : rating
    }
}

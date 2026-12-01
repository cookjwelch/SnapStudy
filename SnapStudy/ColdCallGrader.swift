import Foundation
import FirebaseAILogic

/// The professor's personality for a cold call.
enum ColdCallTone: String, CaseIterable, Identifiable {
    case supportive = "Supportive"
    case socratic = "Socratic"
    case sassy = "Sassy"

    var id: String { rawValue }

    /// Reads a stored tone. The Sassy tone used to be saved as "Sassy Teacher", so that
    /// older setting still opens as Sassy instead of quietly falling back to Supportive.
    init?(rawValue: String) {
        switch rawValue {
        case "Supportive": self = .supportive
        case "Socratic": self = .socratic
        case "Sassy", "Sassy Teacher": self = .sassy
        default: return nil
        }
    }

    /// How the tone is described to the AI.
    var promptText: String {
        switch self {
        case .supportive: "supportive and encouraging"
        case .socratic: "Socratic, curious and probing"
        case .sassy: "sassy, sarcastic"
        }
    }

    /// Extra direction for the feedback, beyond the one-word tone.
    var feedbackStyle: String {
        switch self {
        case .supportive, .socratic:
            ""
        case .sassy:
            """

            - Style: when the answer is wrong or vague, give playful, sarcastic attitude, like an eye roll you can hear, then still teach the key idea. When it's right, sound grudgingly impressed. Keep it witty and light. Tease the answer, never the person, and no profanity.
            """
        }
    }
}

enum ColdCallGraderError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Couldn't grade that answer right now. Pick a rating yourself to continue."
    }
}

/// Grades a spoken (or typed) answer against the card's answer with Gemini,
/// using the same structured-output setup as CardGenerator. The result is a
/// raw grade; ColdCallPolicy decides the final rating.
enum ColdCallGrader {

    /// Context for grading an answer to a follow-up question.
    struct FollowUpContext {
        let followUpQuestion: String
        let firstAnswer: String
    }

    /// Grading and rewording don't need deep reasoning, so the model thinks briefly.
    /// That makes both calls noticeably faster.
    private static let thinking = ThinkingConfig(thinkingLevel: .low)

    /// Grading one answer and rewording questions are short, simple jobs, so Cold Call
    /// asks the faster lite model first and keeps the bigger model as the backup. The
    /// bigger model kept running past its time limit here, which left students waiting
    /// 15 seconds or more. Card generation still starts with the bigger model.
    static let fastModel = CardGenerator.backupModelName
    private static let gradingModels: [(name: String, timeout: TimeInterval)] = [
        (fastModel, 10),
        (CardGenerator.modelName, 15),
    ]

    private static let schema = Schema.object(properties: [
        "verdict": .enumeration(values: ColdCallVerdict.allCases.map(\.rawValue)),
        "rating": .enumeration(values: ["again", "hard", "good", "easy"]),
        "feedback": .string(),
        "followUp": .string(),
    ])

    private struct Answer: Decodable {
        let verdict: String
        let rating: String
        let feedback: String
        let followUp: String
    }

    static func grade(
        question: String,
        referenceAnswer: String,
        transcript: String,
        tone: ColdCallTone,
        followUp: FollowUpContext? = nil
    ) async throws -> ColdCallGrade {
        let followUpLine = followUp.map {
            "\nYour earlier follow-up was: \($0.followUpQuestion). Their first answer was: \($0.firstAnswer)."
        } ?? ""

        let prompt = """
        You are a \(tone.promptText) business school professor running a cold call. Grade the student's spoken answer against the reference answer.
        Question asked: \(question)
        Reference answer: \(referenceAnswer)
        Student's answer (speech transcript, may contain recognition errors): \(transcript)\(followUpLine)

        - verdict: "correct" if the key idea is there, even in different words. "partial" if part of it is there. "vague" if they talk around it without committing to the idea. "incorrect" if it is wrong or missing.
        - rating: "easy" only for a crisp, complete, confident answer. "good" for correct. "hard" for partial or correct only after a follow-up. "again" for incorrect.
        - feedback: one or two spoken sentences, 30 words or fewer, in your tone. When the answer was not correct, include the key idea. Do not use dashes; use commas or periods.\(tone.feedbackStyle)
        - followUp: one probing question if the verdict is "partial" or "vague" AND no follow-up has been asked yet for this card. Otherwise an empty string.
        Ignore filler words and small transcription errors.
        """

        try await UsageLimiter.consume(.coldCallGrade)

        for (modelName, timeout) in gradingModels {
            do {
                let model = AIClient.shared.generativeModel(
                    modelName: modelName,
                    generationConfig: GenerationConfig(responseMIMEType: "application/json", responseSchema: schema,
                                                       thinkingConfig: thinking),
                    requestOptions: RequestOptions(timeout: timeout)
                )
                let response = try await model.generateContent(prompt)
                guard let text = response.text else { continue }
                let answer = try JSONDecoder().decode(Answer.self, from: Data(text.utf8))
                guard let verdict = ColdCallVerdict(rawValue: answer.verdict) else { continue }
                return ColdCallGrade(verdict: verdict, rating: rating(from: answer.rating),
                                     feedback: answer.feedback, followUp: answer.followUp)
            } catch {
                print("😡 ERROR: \(error) grading a cold call answer with \(modelName)")
            }
        }
        throw ColdCallGraderError.unavailable
    }

    /// The rules every spoken wording follows. Grading always checks against the
    /// card's own answer, so a new wording may change the phrasing, never the question.
    private static let wordingRules = """
        - Keep the meaning identical, so the card's answer still fully answers it, and do not reveal the answer.
        - 25 words or fewer.
        - Say symbols and formulas in words (for example "the change in price over the change in yield").
        - If earlier wordings are listed, use clearly different words and sentence structure from all of them.
        - Each question stands alone. No openers that refer to earlier answers or progress, like "you're doing great".
        - Never add facts, examples, formulas, numbers or hints that aren't in the flashcard prompt, and never use words from the secret answer. Any attitude goes in the framing only (a short opener or aside), never in a clue.
        """

    /// The card's answer, for the prompt, so the AI knows exactly what not to give away.
    private static func secretAnswer(_ card: Card) -> String {
        "\n  Secret answer, never say it or hint at it: \(card.back)"
    }

    /// The earlier wordings of a card, for the prompt, or nothing for a card never asked.
    private static func pastWordings(_ wordings: [String]) -> String {
        guard !wordings.isEmpty else { return "" }
        return "\n  Earlier wordings, do not reuse: " + wordings.map { "\"\($0)\"" }.joined(separator: " | ")
    }

    private static let rewordSchema = Schema.object(properties: ["spoken": .string()])

    private struct Reworded: Decodable {
        let spoken: String
    }

    /// "Ask it another way": one new wording for one card, different from every
    /// wording in `avoiding`. Returns nil if Gemini is slow or unavailable.
    static func reworded(_ card: Card, avoiding: [String], tone: ColdCallTone) async -> String? {
        var avoiding = avoiding
        // Two tries: a wording that gives the answer away is thrown out and asked for again.
        for _ in 0..<2 {
            let prompt = """
            A student asked to hear this flashcard question another way. Rewrite it as a question a business school professor would ask out loud during a cold call. Tone: \(tone.promptText).
            \(wordingRules)

            Flashcard prompt: \(card.front)\(secretAnswer(card))\(pastWordings(avoiding))
            """
            do {
                let model = AIClient.shared.generativeModel(
                    modelName: fastModel,
                    generationConfig: GenerationConfig(responseMIMEType: "application/json", responseSchema: rewordSchema,
                                                       thinkingConfig: thinking),
                    requestOptions: RequestOptions(timeout: 10)
                )
                let response = try await model.generateContent(prompt)
                guard let text = response.text else { return nil }
                let spoken = try JSONDecoder().decode(Reworded.self, from: Data(text.utf8)).spoken
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !spoken.isEmpty else { return nil }
                if !ColdCallPolicy.leaksAnswer(spoken, question: card.front, answer: card.back) { return spoken }
                print("😡 ERROR: a reworded question hinted at the answer, asking again")
                avoiding.append(spoken)
            } catch {
                print("😡 ERROR: \(error) rewording a cold call question")
                return nil
            }
        }
        return nil
    }

    private static let questionsSchema = Schema.object(properties: [
        "questions": .array(items: .object(properties: [
            "id": .string(),
            "spoken": .string(),
        ])),
    ])

    private struct SpokenQuestions: Decodable {
        struct Item: Decodable {
            let id: String
            let spoken: String
        }
        let questions: [Item]
    }

    /// One batched call that rewrites card fronts as questions a professor would
    /// ask out loud, keyed by card id. Returns an empty dictionary on failure,
    /// and the session falls back to the raw card fronts.
    static func spokenQuestions(for cards: [Card], tone: ColdCallTone) async -> [String: String] {
        let list = cards.compactMap { card in
            card.id.map { "id \($0): \(card.front)" + secretAnswer(card) + pastWordings(card.recentQuestions ?? []) }
        }
        guard !list.isEmpty else { return [:] }

        let prompt = """
        Rewrite each flashcard prompt as a question a business school professor would ask out loud during a cold call. Tone: \(tone.promptText).
        \(wordingRules)
        Return the same ids.

        Flashcard prompts:
        \(list.joined(separator: "\n"))
        """

        // Only the fast model with a short timeout: if it is slow, the saved wordings are fine.
        for modelName in [fastModel] {
            do {
                let model = AIClient.shared.generativeModel(
                    modelName: modelName,
                    generationConfig: GenerationConfig(responseMIMEType: "application/json", responseSchema: questionsSchema,
                                                       thinkingConfig: thinking),
                    requestOptions: RequestOptions(timeout: 10)
                )
                let response = try await model.generateContent(prompt)
                guard let text = response.text else { continue }
                let result = try JSONDecoder().decode(SpokenQuestions.self, from: Data(text.utf8))
                let cardsById = Dictionary(cards.compactMap { card in card.id.map { ($0, card) } },
                                           uniquingKeysWith: { first, _ in first })
                var questions: [String: String] = [:]
                var leaked: [(card: Card, wording: String)] = []
                for item in result.questions where !item.spoken.trimmingCharacters(in: .whitespaces).isEmpty {
                    // A wording that gives the answer away is set aside for another try.
                    if let card = cardsById[item.id],
                       ColdCallPolicy.leaksAnswer(item.spoken, question: card.front, answer: card.back) {
                        print("😡 ERROR: a rewritten question hinted at the answer, rewording that card again")
                        leaked.append((card, item.spoken))
                        continue
                    }
                    questions[item.id] = item.spoken
                }
                // Each one gets its own rewording, all at once. If that also fails, the card
                // is asked its last safe wording, or as written.
                await withTaskGroup(of: (String, String?).self) { group in
                    for (card, wording) in leaked {
                        guard let id = card.id else { continue }
                        group.addTask {
                            (id, await reworded(card, avoiding: (card.recentQuestions ?? []) + [wording], tone: tone))
                        }
                    }
                    for await (id, wording) in group {
                        if let wording { questions[id] = wording }
                    }
                }
                return questions
            } catch {
                print("😡 ERROR: \(error) rewriting cold call questions with \(modelName)")
            }
        }
        return [:]
    }

    private static func rating(from text: String) -> Rating {
        switch text {
        case "easy": .easy
        case "good": .good
        case "hard": .hard
        default: .again
        }
    }
}

#if DEBUG
extension ColdCallGrader {
    /// Debug check: times the two Cold Call AI calls on real cards and reports how
    /// many questions came back, so a rejected setting can't fail silently.
    static func timingCheck(cards: [Card]) async -> String {
        let start = Date.now
        let questions = await spokenQuestions(for: cards, tone: .supportive)
        let rewrite = Date.now.timeIntervalSince(start)
        var lines = ["Rewrite: \(String(format: "%.1f", rewrite)) s for \(cards.count) cards, \(questions.count) questions back"]
        for card in cards.prefix(2) {
            let gradeStart = Date.now
            do {
                let grade = try await self.grade(question: card.front, referenceAnswer: card.back,
                                                 transcript: card.back, tone: .supportive)
                lines.append("Grade: \(String(format: "%.1f", Date.now.timeIntervalSince(gradeStart))) s, \(grade.verdict.rawValue)")
            } catch {
                lines.append("Grade failed: \(error.localizedDescription)")
            }
        }
        if let first = cards.first, let spoken = first.id.flatMap({ questions[$0] }) {
            lines.append("Example: \(first.front) -> \(spoken)")
        }
        return lines.joined(separator: "\n")
    }
}
#endif

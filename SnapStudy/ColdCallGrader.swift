import Foundation
import FirebaseAILogic

/// The professor's personality for a cold call.
enum ColdCallTone: String, CaseIterable, Identifiable {
    case supportive = "Supportive"
    case socratic = "Socratic"
    case tough = "Tough Professor"

    var id: String { rawValue }

    /// How the tone is described to the AI.
    var promptText: String {
        switch self {
        case .supportive: "supportive and encouraging"
        case .socratic: "Socratic, curious and probing"
        case .tough: "tough but fair, demanding precision"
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
        - feedback: one or two spoken sentences, 30 words or fewer, in your tone. When the answer was not correct, include the key idea.
        - followUp: one probing question if the verdict is "partial" or "vague" AND no follow-up has been asked yet for this card. Otherwise an empty string.
        Ignore filler words and small transcription errors.
        """

        for modelName in [CardGenerator.modelName, CardGenerator.backupModelName] {
            do {
                let model = FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(
                    modelName: modelName,
                    generationConfig: GenerationConfig(responseMIMEType: "application/json", responseSchema: schema),
                    requestOptions: RequestOptions(timeout: 15)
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

    private static func rating(from text: String) -> Rating {
        switch text {
        case "easy": .easy
        case "good": .good
        case "hard": .hard
        default: .again
        }
    }
}

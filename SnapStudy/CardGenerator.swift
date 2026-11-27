import Foundation
import UIKit
import FirebaseAILogic

enum GenerationError: LocalizedError {
    case notEnoughText
    case badResponse
    case serviceUnavailable

    var errorDescription: String? {
        switch self {
        case .notEnoughText:
            "Couldn't find enough readable text on these pages. Try a clearer scan or a page with more words."
        case .badResponse:
            "The AI response couldn't be turned into flashcards. Please try again."
        case .serviceUnavailable:
            "Couldn't reach the AI service right now. Check your internet connection and try again in a moment."
        }
    }
}

/// Turns recognized text into flashcards using Gemini through Firebase AI Logic.
/// No API key lives in the app. Firebase handles access.
enum CardGenerator {
    /// Check the Firebase AI Logic docs for the current recommended Flash model.
    static let modelName = "gemini-3.8-flash"

    /// A smaller, faster model used for the retry, so one overloaded model
    /// doesn't stop the app from making cards.
    static let backupModelName = "gemini-3.5-flash-lite"

    /// Seconds to wait for Gemini before giving up. The SDK default is 180,
    /// which would leave the user staring at a spinner when Gemini is busy.
    static let requestTimeout: TimeInterval = 30

    /// Keeps requests fast and cheap. Roughly 8 to 10 dense slides.
    static let maxInputCharacters = 15_000

    /// The JSON shape we require back. Fields are required by default.
    private static let schema = Schema.object(
        properties: [
            "title": .string(),
            "cards": .array(
                items: .object(
                    properties: [
                        "front": .string(),
                        "back": .string(),
                    ]
                )
            ),
        ]
    )

    /// The first attempt uses the main model, the retry uses the backup.
    private static let models = [modelName, backupModelName].map { name in
        AIClient.shared.generativeModel(
            modelName: name,
            generationConfig: GenerationConfig(
                temperature: 0.4,
                responseMIMEType: "application/json",
                responseSchema: schema
            ),
            requestOptions: RequestOptions(timeout: requestTimeout)
        )
    }

    /// - Parameters:
    ///   - text: the text of the pages (from OCR or the PDF itself).
    ///   - images: diagram pages to send as pictures, chosen by PagePlanner.
    static func generate(from text: String, images: [UIImage] = [], maxCards: Int = 12) async throws -> GeneratedDeck {
        let source = String(text.prefix(maxInputCharacters))
        // With diagram images attached, the AI can work even when there is little text.
        guard !images.isEmpty || source.trimmingCharacters(in: .whitespacesAndNewlines).count > 40 else {
            throw GenerationError.notEnoughText
        }

        // Counts against the daily limit. Throws a friendly message once it is used up.
        try await UsageLimiter.consume(.deckGeneration)

        let imageRule = images.isEmpty ? "" : """

        - Some pages are attached as images because they are mostly diagrams, charts or figures. \
        Read them and make cards from what they show too.
        """

        let prompt = """
        You are making study flashcards for a graduate business student from their scanned \
        class material. The text came from OCR, so it may contain small recognition errors.

        Rules:
        - Write up to \(maxCards) cards. Fewer is fine if the material is short.
        - Each card tests one idea: a key concept, definition, formula, framework, or cause and effect.
        - "front" is a clear question or prompt. "back" is the answer in 25 words or fewer.
        - Prefer questions that require understanding over trivia.
        - Use only information found in the text. Do not add outside facts.
        - Silently fix obvious OCR errors. Skip page numbers, headers, logistics, and slide decoration.
        - "title" is a short deck title of 2 to 6 words describing the topic.\(imageRule)

        Material:
        \(source)
        """

        // The prompt and any diagram images travel together in one request.
        // Images are shrunk and compressed first to keep the request fast.
        var parts: [any Part] = [TextPart(prompt)]
        for image in images {
            guard let jpeg = image.preparedForOCR(maxDimension: 1024).jpegData(compressionQuality: 0.7) else {
                print("😡 ERROR: Could not compress a diagram page to JPEG, skipping it")
                continue
            }
            parts.append(InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
        }
        let request = [ModelContent(parts: parts)]

        // One retry covers a malformed response or an overloaded main model.
        var lastError: Error = GenerationError.badResponse
        for (model, name) in zip(models, [modelName, backupModelName]) {
            do {
                let response = try await model.generateContent(request)
                guard let json = response.text, let data = json.data(using: .utf8) else {
                    throw GenerationError.badResponse
                }
                let deck = try JSONDecoder().decode(GeneratedDeck.self, from: data)
                let cards = deck.cards.filter {
                    !$0.front.trimmingCharacters(in: .whitespaces).isEmpty &&
                    !$0.back.trimmingCharacters(in: .whitespaces).isEmpty
                }
                guard !cards.isEmpty else { throw GenerationError.badResponse }
                return GeneratedDeck(title: deck.title, cards: cards)
            } catch {
                print("😡 ERROR: \(error) generating cards with \(name)")
                lastError = error
            }
        }

        // Firebase errors are technical (for example "GenerateContentError error 0"),
        // so the user sees a plain message and the details stay in the console.
        if lastError is GenerationError { throw lastError }
        if lastError is DecodingError { throw GenerationError.badResponse }
        throw GenerationError.serviceUnavailable
    }
}

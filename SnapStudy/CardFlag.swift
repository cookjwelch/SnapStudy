import Foundation

/// Why someone flagged a card. The raw value is what gets stored and logged.
nonisolated enum FlagReason: String, CaseIterable, Identifiable {
    case wrongAnswer = "wrong_answer"
    case unclearQuestion = "unclear_question"
    case duplicate
    case notUseful = "not_useful"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wrongAnswer: "Wrong answer"
        case .unclearQuestion: "Unclear question"
        case .duplicate: "Duplicate"
        case .notUseful: "Not useful"
        }
    }
}

/// One flag report, saved to the top-level `cardFeedback` collection so the developer
/// can see flags from every tester in the Firebase console. The security rules let
/// people create these but never read them back.
nonisolated struct CardFeedback: Codable, Equatable {
    let uid: String
    let deckId: String
    let cardId: String
    let reason: String
    let front: String
    let back: String
    let createdAt: Date
    let appVersion: String

    /// "1.0 (3)", from the app's Info.plist.
    static var currentAppVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

import Foundation

/// Switches and constants for the beta. Kept in one file so they are easy to find.
nonisolated enum BetaConfig {
    /// When false, the welcome screen is skipped and signed-out people see the login screen, like before.
    static let guestModeEnabled = true

    /// Daily AI limits per person. They reset at local midnight. The Firestore rules
    /// (firestore.rules) repeat these numbers, so change both together.
    static let deckGenerationsPerDay = 15
    static let conceptMapBuildsPerDay = 3
    static let coldCallGradesPerDay = 150

    /// Placeholder until the real privacy policy page is published.
    static let privacyPolicyURLString = "https://example.com/snapstudy-privacy"

    static var privacyPolicyURL: URL? { URL(string: privacyPolicyURLString) }
}

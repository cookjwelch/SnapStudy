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

    /// The public privacy policy (a GitHub Gist copy of PRIVACY.md). Update both together.
    static let privacyPolicyURLString = "https://gist.github.com/cookjwelch/24c7ecb1872c068f5a961cda6f5db09c"

    static var privacyPolicyURL: URL? { URL(string: privacyPolicyURLString) }
}

import Foundation

/// Switches and constants for the beta. Kept in one file so they are easy to find.
nonisolated enum BetaConfig {
    /// When false, the welcome screen is skipped and signed-out people see the login screen, like before.
    static let guestModeEnabled = true

    /// Placeholder until the real privacy policy page is published.
    static let privacyPolicyURLString = "https://example.com/snapstudy-privacy"

    static var privacyPolicyURL: URL? { URL(string: privacyPolicyURLString) }
}

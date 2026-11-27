import Foundation

/// Which screen a signed-out or guest person sees. Plain Swift, so it is unit tested.
nonisolated enum GuestFlow {
    enum Screen: Equatable {
        case home
        case welcome
        case login
    }

    /// Signed in (guests included) always goes home. Signed out sees the welcome
    /// screen, unless guest mode is off or they already chose "I have an account".
    static func screen(isSignedIn: Bool, guestModeEnabled: Bool, wantsLogin: Bool) -> Screen {
        if isSignedIn { return .home }
        if guestModeEnabled && !wantsLogin { return .welcome }
        return .login
    }

    /// UserDefaults keys for the banner counters.
    static let dismissalsKey = "beta.guestBannerDismissals"
    static let sessionsKey = "beta.completedReviewSessions"

    /// The "Save your decks" banner. It shows once a guest has a deck. If they dismiss
    /// it, it comes back once after their third completed review session, then never again.
    static func shouldShowBanner(isGuest: Bool, deckCount: Int, completedSessions: Int, dismissals: Int) -> Bool {
        guard isGuest, deckCount >= 1 else { return false }
        switch dismissals {
        case 0: return true
        case 1: return completedSessions >= 3
        default: return false
        }
    }

    /// Counts a finished review session (at least one card rated, not practice).
    static func recordCompletedSession(in defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: sessionsKey) + 1, forKey: sessionsKey)
    }
}

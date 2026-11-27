import Testing
import Foundation
@testable import SnapStudy

struct GuestFlowTests {
    @Test func signedInPeopleAlwaysGoHome() {
        #expect(GuestFlow.screen(isSignedIn: true, guestModeEnabled: true, wantsLogin: false) == .home)
        #expect(GuestFlow.screen(isSignedIn: true, guestModeEnabled: false, wantsLogin: true) == .home)
    }

    @Test func signedOutSeesWelcomeFirst() {
        #expect(GuestFlow.screen(isSignedIn: false, guestModeEnabled: true, wantsLogin: false) == .welcome)
    }

    @Test func iHaveAnAccountOpensLogin() {
        #expect(GuestFlow.screen(isSignedIn: false, guestModeEnabled: true, wantsLogin: true) == .login)
    }

    @Test func guestModeOffGoesStraightToLogin() {
        #expect(GuestFlow.screen(isSignedIn: false, guestModeEnabled: false, wantsLogin: false) == .login)
    }

    @Test func bannerNeedsAGuestWithADeck() {
        #expect(!GuestFlow.shouldShowBanner(isGuest: false, deckCount: 3, completedSessions: 5, dismissals: 0))
        #expect(!GuestFlow.shouldShowBanner(isGuest: true, deckCount: 0, completedSessions: 0, dismissals: 0))
        #expect(GuestFlow.shouldShowBanner(isGuest: true, deckCount: 1, completedSessions: 0, dismissals: 0))
    }

    @Test func dismissedBannerReturnsAfterThreeSessionsOnce() {
        #expect(!GuestFlow.shouldShowBanner(isGuest: true, deckCount: 1, completedSessions: 2, dismissals: 1))
        #expect(GuestFlow.shouldShowBanner(isGuest: true, deckCount: 1, completedSessions: 3, dismissals: 1))
        #expect(!GuestFlow.shouldShowBanner(isGuest: true, deckCount: 1, completedSessions: 9, dismissals: 2))
    }

    @Test func completedSessionsAreCounted() {
        let name = "GuestFlowTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else {
            Issue.record("Could not create test UserDefaults")
            return
        }
        GuestFlow.recordCompletedSession(in: defaults)
        GuestFlow.recordCompletedSession(in: defaults)
        #expect(defaults.integer(forKey: GuestFlow.sessionsKey) == 2)
        defaults.removePersistentDomain(forName: name)
    }
}

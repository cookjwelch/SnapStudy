import Observation

/// A screen an App Intent asks the app to open.
enum Route: Equatable {
    /// A review of one deck's due cards, or of every due card when the id is nil.
    case review(deckId: String?)
    /// A cold call on one deck, or on every deck when the id is nil.
    case coldCall(deckId: String?)
    case conceptMap
}

/// Hands routes from App Intents to the app. An intent sets `pending`, and
/// RootView opens that screen once the user is signed in and the cards have loaded.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()
    var pending: Route?
}

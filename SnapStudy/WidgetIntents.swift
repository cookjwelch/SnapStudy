import AppIntents

// Shared with the widget extension. These run when a widget button is tapped,
// without opening the app, so they only touch the App Group snapshot and queue.
// No Firebase. The app applies queued ratings the next time it opens.
// The system redraws the widget by itself as soon as perform() returns, so the
// intents don't ask for a reload (a second reload could race and show old data).

/// "Show answer" on the widget.
struct RevealAnswerIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Answer"
    static let isDiscoverable = false

    @Parameter(title: "Card")
    var cardId: String

    init() {}

    init(cardId: String) {
        self.cardId = cardId
    }

    func perform() async throws -> some IntentResult {
        let defaults = AppGroup.defaults
        guard AppGroup.siriAndWidgetsEnabled, let snapshot = StudySnapshot.load(from: defaults) else {
            return .result()
        }
        snapshot.revealing(cardId).save(to: defaults)
        return .result()
    }
}

/// "Again", "Got it" and the other rating buttons on the widget.
struct RateWidgetCardIntent: AppIntent {
    static let title: LocalizedStringResource = "Rate Card"
    static let isDiscoverable = false

    @Parameter(title: "Card")
    var cardId: String

    /// The Rating raw value: 0 Again, 3 Hard, 4 Good, 5 Easy.
    @Parameter(title: "Rating")
    var rating: Int

    init() {}

    init(cardId: String, rating: Int) {
        self.cardId = cardId
        self.rating = rating
    }

    func perform() async throws -> some IntentResult {
        let defaults = AppGroup.defaults
        guard AppGroup.siriAndWidgetsEnabled, let snapshot = StudySnapshot.load(from: defaults) else {
            return .result()
        }
        PendingRatingQueue(defaults: defaults).append(PendingRating(cardId: cardId, rating: rating, ratedAt: .now))
        snapshot.removing(cardId).save(to: defaults)
        return .result()
    }
}

import AppIntents
import CoreSpotlight

/// A deck as Siri, Shortcuts and Spotlight see it. IndexedEntity lets the app put
/// decks into Spotlight, so searching "Fixed Income" on the home screen finds them.
struct DeckEntity: AppEntity, IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Deck"
    static let defaultQuery = DeckQuery()

    let id: String          // the Firestore deck id, so saved shortcuts keep working
    let title: String
    let dueCount: Int

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(dueCount) due")
    }

    init(_ summary: DeckSummary) {
        id = summary.id
        title = summary.title
        dueCount = summary.dueCount
    }
}

/// Finds decks in the snapshot the app shares through the App Group.
struct DeckQuery: EntityStringQuery {
    private var decks: [DeckSummary] {
        StudySnapshot.load(from: AppGroup.snapshotFile)?.decks ?? []
    }

    func entities(for identifiers: [DeckEntity.ID]) async throws -> [DeckEntity] {
        decks.filter { identifiers.contains($0.id) }.map(DeckEntity.init)
    }

    func entities(matching string: String) async throws -> [DeckEntity] {
        IntentReplies.decks(matching: string, in: decks).map(DeckEntity.init)
    }

    func suggestedEntities() async throws -> [DeckEntity] {
        decks.map(DeckEntity.init)
    }
}

/// What runs when a deck is tapped in Spotlight: open a review of that deck.
struct OpenDeckIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Deck"

    @Parameter(title: "Deck")
    var target: DeckEntity

    func perform() async throws -> some IntentResult {
        guard IntentReplies.isEnabled else { return .result() }
        let deckId = target.id
        await MainActor.run { AppRouter.shared.pending = .review(deckId: deckId) }
        return .result()
    }
}

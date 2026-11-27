import AppIntents

/// A deck as Siri, Shortcuts and Spotlight see it.
struct DeckEntity: AppEntity {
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

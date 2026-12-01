import Foundation
import FirebaseFirestore
import Observation

enum StoreError: LocalizedError {
    case notSignedIn
    var errorDescription: String? { "You need to be signed in." }
}

/// Owns all decks and cards for the signed-in user.
/// Real-time Firestore listeners keep `decks` and `cards` in sync across devices.
@MainActor
@Observable
final class DeckStore {
    private(set) var decks: [Deck] = [] {
        didSet { scheduleWidgetSnapshot() }
    }
    private(set) var cards: [Card] = [] {
        didSet { scheduleWidgetSnapshot() }
    }
    private(set) var reviews: [ReviewLog] = []
    /// False until Firestore sends the first list of decks, so the home screen
    /// can show "Loading" instead of flashing "No decks yet".
    private(set) var hasLoadedDecks = false
    /// False until Firestore sends the first list of cards, so widget ratings
    /// aren't applied before the cards they belong to have arrived.
    private(set) var hasLoadedCards = false
    var errorMessage: String?

    @ObservationIgnored private var listeners: [ListenerRegistration] = []
    @ObservationIgnored private var uid: String?
    @ObservationIgnored private var widgetSnapshotTask: Task<Void, Never>?

    private var db: Firestore { Firestore.firestore() }

    private func userRef(_ uid: String) -> DocumentReference {
        db.collection("users").document(uid)
    }

    // MARK: - Listening

    func start(uid: String) {
        guard uid != self.uid else { return }
        stop()
        self.uid = uid
        let user = userRef(uid)

        // Firestore delivers snapshots on the main thread, so assumeIsolated is safe here.
        listeners.append(
            user.collection("decks")
                .order(by: "createdAt", descending: true)
                .addSnapshotListener { [weak self] snapshot, error in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.hasLoadedDecks = true
                        if let error {
                            self.errorMessage = error.localizedDescription
                            return
                        }
                        self.decks = snapshot?.documents.compactMap { try? $0.data(as: Deck.self) } ?? []
                    }
                }
        )

        listeners.append(
            user.collection("cards")
                .addSnapshotListener { [weak self] snapshot, error in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        if let error {
                            self.errorMessage = error.localizedDescription
                            return
                        }
                        self.cards = snapshot?.documents.compactMap { try? $0.data(as: Card.self) } ?? []
                        self.hasLoadedCards = true
                    }
                }
        )

        // Only the last 30 days are needed for the charts, so older history isn't downloaded.
        let monthAgo = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
        listeners.append(
            user.collection("reviews")
                .whereField("date", isGreaterThan: monthAgo)
                .addSnapshotListener { [weak self] snapshot, error in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        if let error {
                            self.errorMessage = error.localizedDescription
                            return
                        }
                        self.reviews = snapshot?.documents.compactMap { try? $0.data(as: ReviewLog.self) } ?? []
                    }
                }
        )
    }

    func stop() {
        listeners.forEach { $0.remove() }
        listeners = []
        uid = nil
        decks = []
        cards = []
        reviews = []
        hasLoadedDecks = false
        hasLoadedCards = false
        // Signed out: the widget must not keep showing this account's cards.
        widgetSnapshotTask?.cancel()
        widgetSnapshotTask = nil
        WidgetSync.clear()
    }

    // MARK: - Widget

    /// Rewrites the widget's snapshot at most once every 2 seconds, so a burst of
    /// changes (like a review session) doesn't redraw the widget over and over.
    private func scheduleWidgetSnapshot() {
        guard uid != nil, widgetSnapshotTask == nil else { return }
        widgetSnapshotTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled, self.uid != nil else { return }
            self.widgetSnapshotTask = nil
            WidgetSync.write(decks: self.decks, cards: self.cards)
        }
    }

    /// Applies ratings given on the widget while the app was closed, then removes
    /// them from the queue. Runs at launch and each time the app comes back.
    func drainPendingRatings() {
        guard hasLoadedCards else { return }
        let queue = PendingRatingQueue(file: AppGroup.queueFile)
        let entries = queue.all()
        guard !entries.isEmpty else { return }
        let existing = Set(cards.compactMap(\.id))
        var applied = 0
        var again = 0
        for entry in PendingRatingQueue.resolve(entries, existingCardIds: existing) {
            guard let card = cards.first(where: { $0.id == entry.cardId }) else { continue }
            guard let rating = Rating(rawValue: entry.rating) else {
                print("😡 ERROR: Unknown widget rating \(entry.rating) for card \(entry.cardId)")
                continue
            }
            record(rating, for: card, source: ReviewLog.widgetSource, at: entry.ratedAt)
            applied += 1
            if rating == .again { again += 1 }
        }
        AnalyticsService.reviewCompleted(cardsReviewed: applied, againCount: again, source: .widget)
        // Everything read is handled, including duplicates and deleted cards.
        queue.remove(entries)
    }

    // MARK: - Queries

    func cards(in deck: Deck) -> [Card] {
        cards.filter { $0.deckId == deck.id }.sorted { $0.dueDate < $1.dueDate }
    }

    /// Cards due now, oldest first. Pass a deck to limit to that deck.
    func dueCards(in deck: Deck? = nil, now: Date = .now) -> [Card] {
        cards
            .filter { $0.dueDate <= now && (deck == nil || $0.deckId == deck?.id) }
            .sorted { $0.dueDate < $1.dueDate }
    }

    func count(_ stage: Card.Stage, in deck: Deck? = nil) -> Int {
        cards.filter { $0.stage == stage && (deck == nil || $0.deckId == deck?.id) }.count
    }

    // MARK: - Writes

    /// Saves a new deck and all its cards in one atomic batch.
    func createDeck(title: String, pageCount: Int, drafts: [DraftCard]) async throws {
        guard let uid else { throw StoreError.notSignedIn }
        let user = userRef(uid)
        let deckRef = user.collection("decks").document()
        let batch = db.batch()

        let deck = Deck(id: nil, title: title, createdAt: .now, sourcePageCount: pageCount)
        try batch.setData(from: deck, forDocument: deckRef)

        for draft in drafts {
            let card = Card(id: nil, deckId: deckRef.documentID, front: draft.front, back: draft.back)
            try batch.setData(from: card, forDocument: user.collection("cards").document())
        }
        try await batch.commit()
    }

    /// Applies a rating, updates the UI right away, saves to Firestore,
    /// and returns the updated card.
    @discardableResult
    func record(_ rating: Rating, for card: Card, source: String? = nil, at date: Date = .now) -> Card {
        // Start from the newest copy in memory, so a flag or Cold Call wording saved since
        // the session began isn't wiped when the whole card is written back.
        let latest = cards.first { $0.id == card.id } ?? card
        let updated = Scheduler.review(latest, rating: rating, now: date)
        if let index = cards.firstIndex(where: { $0.id == card.id }) {
            cards[index] = updated
        }
        save(updated)
        logReview(rating, for: card, source: source, at: date)
        return updated
    }

    /// Saves one review log entry for the Stats chart.
    private func logReview(_ rating: Rating, for card: Card, source: String?, at date: Date) {
        guard let uid, let cardId = card.id else { return }
        let log = ReviewLog(id: nil, cardId: cardId, deckId: card.deckId, rating: rating.rawValue, date: date, source: source)
        do {
            try userRef(uid).collection("reviews").addDocument(from: log)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) saving review log for card \(cardId)")
            errorMessage = error.localizedDescription
        }
    }

    func save(_ card: Card) {
        guard let uid, let id = card.id else { return }
        do {
            try userRef(uid).collection("cards").document(id).setData(from: card)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Remembers how Cold Call just asked a card, so the next session words it differently.
    /// The copy in memory changes first, so a rating saved right after keeps the history.
    func rememberQuestion(_ question: String, for card: Card) {
        guard let uid, let id = card.id, let index = cards.firstIndex(where: { $0.id == id }) else { return }
        let history = ColdCallPolicy.remembering(question, in: cards[index].recentQuestions)
        cards[index].recentQuestions = history
        let ref = userRef(uid).collection("cards").document(id)
        Task {
            do {
                try await ref.updateData(["recentQuestions": history])
            } catch {
                print("😡 ERROR: \(error.localizedDescription) saving the Cold Call wording for card \(id)")
            }
        }
    }

    /// Marks a card as flagged and sends a copy of the report to the `cardFeedback`
    /// collection, so the developer can see flags from every tester. Waits for the server.
    func flag(_ card: Card, reason: FlagReason) async throws {
        guard let uid, let id = card.id else { return }
        let now = Date.now
        let batch = db.batch()
        batch.updateData(["flaggedAt": Timestamp(date: now), "flagReason": reason.rawValue],
                         forDocument: userRef(uid).collection("cards").document(id))
        let report = CardFeedback(uid: uid, deckId: card.deckId, cardId: id, reason: reason.rawValue,
                                  front: card.front, back: card.back, createdAt: now,
                                  appVersion: CardFeedback.currentAppVersion)
        try batch.setData(from: report, forDocument: db.collection("cardFeedback").document())
        try await batch.commit()
        // Only the reason is logged, never the card text.
        AnalyticsService.cardFlagged(reason: reason.rawValue)
    }

    func delete(_ card: Card) {
        guard let uid, let id = card.id else { return }
        userRef(uid).collection("cards").document(id).delete()
    }

    /// Deletes a deck and every card in it.
    func delete(_ deck: Deck) async throws {
        guard let uid, let deckId = deck.id else { return }
        let user = userRef(uid)
        let batch = db.batch()
        for card in cards where card.deckId == deckId {
            if let id = card.id {
                batch.deleteDocument(user.collection("cards").document(id))
            }
        }
        batch.deleteDocument(user.collection("decks").document(deckId))
        try await batch.commit()
    }

    // MARK: - Concept map (Labs)

    /// One-time read of the saved concept map, or nil if none was built yet.
    /// Not a live listener, so nothing runs unless the map screen asks for it.
    func loadConceptMap() async throws -> ConceptMap? {
        guard let uid else { throw StoreError.notSignedIn }
        let snapshot = try await conceptMapRef(uid).getDocument()
        guard snapshot.exists else { return nil }
        return try snapshot.data(as: ConceptMap.self)
    }

    /// Saves the map as one document, replacing the previous one.
    func saveConceptMap(_ map: ConceptMap) async throws {
        guard let uid else { throw StoreError.notSignedIn }
        let encoded = try Firestore.Encoder().encode(map)
        try await conceptMapRef(uid).setData(encoded)
    }

    private func conceptMapRef(_ uid: String) -> DocumentReference {
        userRef(uid).collection("conceptMaps").document("current")
    }

    // MARK: - Demo data (debug builds only)

    #if DEBUG
    /// Saves the demo decks, their cards and their review history. A Firestore batch
    /// holds at most 500 writes, so a new batch starts every 400 writes.
    func saveDemoData(_ decks: [DemoData.SimulatedDeck]) async throws {
        guard let uid else { throw StoreError.notSignedIn }
        let user = userRef(uid)
        var batch = db.batch()
        var writes = 0
        func count() async throws {
            writes += 1
            if writes >= 400 {
                try await batch.commit()
                batch = db.batch()
                writes = 0
            }
        }

        for simulated in decks {
            let deckRef = user.collection("decks").document()
            let deck = Deck(id: nil, title: simulated.title, createdAt: simulated.createdAt, sourcePageCount: 6)
            try batch.setData(from: deck, forDocument: deckRef)
            try await count()
            for (card, reviews) in simulated.cards {
                let cardRef = user.collection("cards").document()
                var saved = card
                saved.deckId = deckRef.documentID
                try batch.setData(from: saved, forDocument: cardRef)
                try await count()
                for review in reviews {
                    let log = ReviewLog(id: nil, cardId: cardRef.documentID, deckId: deckRef.documentID,
                                        rating: review.rating.rawValue, date: review.date)
                    try batch.setData(from: log, forDocument: user.collection("reviews").document())
                    try await count()
                }
            }
        }
        if writes > 0 { try await batch.commit() }
    }

    /// Deletes decks with the given titles, their cards and their review logs.
    func removeDemoData(titles: Set<String>) async throws {
        guard let uid else { throw StoreError.notSignedIn }
        for deck in decks where titles.contains(deck.title) {
            guard let deckId = deck.id else { continue }
            let logs = try await userRef(uid).collection("reviews").whereField("deckId", isEqualTo: deckId).getDocuments()
            for chunk in stride(from: 0, to: logs.documents.count, by: 400) {
                let batch = db.batch()
                for document in logs.documents[chunk..<min(chunk + 400, logs.documents.count)] {
                    batch.deleteDocument(document.reference)
                }
                try await batch.commit()
            }
            try await delete(deck)
        }
    }
    #endif
}

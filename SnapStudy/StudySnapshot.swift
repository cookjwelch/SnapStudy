import Foundation

// Shared with the widget extension, so this file uses Foundation only. No Firebase.

/// The App Group that the app, its widget and its App Intents share.
nonisolated enum AppGroup {
    static let identifier = "group.com.cook.SnapStudy"
    /// The Labs flag for Siri and the interactive widget. The app copies it here.
    static let siriAndWidgetsFlag = "labs.siriAndWidgets"

    /// The shared folder the app and the widget both can read and write.
    static var folder: URL? {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) else {
            print("😡 ERROR: Could not open the App Group folder \(identifier)")
            return nil
        }
        return url
    }

    /// The widget's data lives in files, not UserDefaults: a file is on disk the
    /// moment it is written, so the widget always redraws with the latest state.
    /// (UserDefaults writes to disk a few seconds later, which made the widget
    /// show the state from one tap earlier.)
    static var snapshotFile: URL? { folder?.appending(path: "StudySnapshot.json") }
    static var queueFile: URL? { folder?.appending(path: "PendingRatings.json") }

    /// True when the interactive widget and Siri features are turned on in Labs.
    static var siriAndWidgetsEnabled: Bool {
        defaults?.bool(forKey: siriAndWidgetsFlag) ?? false
    }

    /// The shared storage, or nil if the App Group isn't set up for this target.
    static var defaults: UserDefaults? {
        guard let defaults = UserDefaults(suiteName: identifier) else {
            print("😡 ERROR: Could not open the App Group storage \(identifier)")
            return nil
        }
        return defaults
    }
}

/// One due card, trimmed down for the widget.
nonisolated struct WidgetCard: Codable, Hashable, Identifiable {
    var id: String          // Firestore card id
    var deckId: String
    var deckTitle: String
    var front: String
    var back: String
}

/// A deck's name and how many of its cards are due, for the widget and intents.
nonisolated struct DeckSummary: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var dueCount: Int
}

/// What the widget and intents know about your studying. The app writes it
/// to the shared App Group storage, and they read it without Firebase.
nonisolated struct StudySnapshot: Codable {
    var updatedAt: Date
    var dueCount: Int
    var nextDue: [WidgetCard]       // up to 10, oldest due first
    var decks: [DeckSummary]
    var revealedCardId: String?     // widget flip state

    static let maxCards = 10
    static let maxTextLength = 140

    /// The saved snapshot, or nil if there isn't one yet.
    static func load(from file: URL?) -> StudySnapshot? {
        guard let file, FileManager.default.fileExists(atPath: file.path()) else { return nil }
        do {
            return try JSONDecoder().decode(StudySnapshot.self, from: Data(contentsOf: file))
        } catch {
            print("😡 ERROR: \(error.localizedDescription) reading the widget snapshot")
            return nil
        }
    }

    /// Saves in one step (written to a temporary file, then swapped in), so a
    /// reader never sees half a file.
    func save(to file: URL?) {
        guard let file else { return }
        do {
            try JSONEncoder().encode(self).write(to: file, options: .atomic)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) saving the widget snapshot")
        }
    }

    static func clear(file: URL?) {
        guard let file, FileManager.default.fileExists(atPath: file.path()) else { return }
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) clearing the widget snapshot")
        }
    }

    /// The widget flipped this card to show its answer. Only the card on top can flip.
    func revealing(_ cardId: String) -> StudySnapshot {
        var copy = self
        if nextDue.first?.id == cardId { copy.revealedCardId = cardId }
        return copy
    }

    /// The card was rated on the widget: it leaves the list, the counts drop by one,
    /// and the next card shows its question.
    func removing(_ cardId: String) -> StudySnapshot {
        guard let card = nextDue.first(where: { $0.id == cardId }) else { return self }
        var copy = self
        copy.nextDue.removeAll { $0.id == cardId }
        copy.dueCount = max(dueCount - 1, 0)
        if let index = copy.decks.firstIndex(where: { $0.id == card.deckId }) {
            copy.decks[index].dueCount = max(copy.decks[index].dueCount - 1, 0)
        }
        copy.revealedCardId = nil
        return copy
    }

    /// Shortens card text so it fits a widget.
    static func truncated(_ text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > maxTextLength else { return text }
        return String(text.prefix(maxTextLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// A rating given from the widget, waiting for the app to apply it.
nonisolated struct PendingRating: Codable, Hashable {
    var cardId: String
    var rating: Int          // Rating.rawValue
    var ratedAt: Date
}

/// The ratings the widget has queued up, in a file in the App Group folder. The widget appends, and the app reads,
/// applies and then removes what it handled. Pure logic, unit tested.
nonisolated struct PendingRatingQueue {
    let file: URL?

    func all() -> [PendingRating] {
        guard let file, FileManager.default.fileExists(atPath: file.path()) else { return [] }
        do {
            return try JSONDecoder().decode([PendingRating].self, from: Data(contentsOf: file))
        } catch {
            print("😡 ERROR: \(error.localizedDescription) reading the widget ratings queue")
            return []
        }
    }

    func append(_ rating: PendingRating) {
        write(all() + [rating])
    }

    /// Removes the entries the app has handled. Anything the widget added in the
    /// meantime stays in the queue for next time.
    func remove(_ handled: [PendingRating]) {
        var remaining = all()
        for entry in handled {
            if let index = remaining.firstIndex(of: entry) { remaining.remove(at: index) }
        }
        write(remaining)
    }

    func clear() {
        write([])
    }

    /// The entries to apply, oldest first: one per card (the earliest), and only
    /// for cards that still exist.
    static func resolve(_ entries: [PendingRating], existingCardIds: Set<String>) -> [PendingRating] {
        var seen = Set<String>()
        return entries
            .sorted { $0.ratedAt < $1.ratedAt }
            .filter { existingCardIds.contains($0.cardId) && seen.insert($0.cardId).inserted }
    }

    private func write(_ entries: [PendingRating]) {
        guard let file else { return }
        do {
            if entries.isEmpty {
                if FileManager.default.fileExists(atPath: file.path()) { try FileManager.default.removeItem(at: file) }
            } else {
                try JSONEncoder().encode(entries).write(to: file, options: .atomic)
            }
        } catch {
            print("😡 ERROR: \(error.localizedDescription) saving the widget ratings queue")
        }
    }
}

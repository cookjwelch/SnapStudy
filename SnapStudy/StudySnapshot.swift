import Foundation

// Shared with the widget extension, so this file uses Foundation only. No Firebase.

/// The App Group that the app, its widget and its App Intents share.
nonisolated enum AppGroup {
    static let identifier = "group.com.cook.SnapStudy"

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

    static let storageKey = "widget.studySnapshot"
    static let maxCards = 10
    static let maxTextLength = 140

    /// The saved snapshot, or nil if there isn't one yet.
    static func load(from defaults: UserDefaults?) -> StudySnapshot? {
        guard let data = defaults?.data(forKey: storageKey) else { return nil }
        do {
            return try JSONDecoder().decode(StudySnapshot.self, from: data)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) reading the widget snapshot")
            return nil
        }
    }

    func save(to defaults: UserDefaults?) {
        guard let defaults else { return }
        do {
            defaults.set(try JSONEncoder().encode(self), forKey: Self.storageKey)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) saving the widget snapshot")
        }
    }

    static func clear(from defaults: UserDefaults?) {
        defaults?.removeObject(forKey: storageKey)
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

/// The ratings the widget has queued up. The widget appends, and the app reads,
/// applies and then removes what it handled. Pure logic, unit tested.
nonisolated struct PendingRatingQueue {
    static let storageKey = "widget.pendingRatings"
    let defaults: UserDefaults?

    func all() -> [PendingRating] {
        guard let data = defaults?.data(forKey: Self.storageKey) else { return [] }
        do {
            return try JSONDecoder().decode([PendingRating].self, from: data)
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
        defaults?.removeObject(forKey: Self.storageKey)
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
        guard let defaults else { return }
        if entries.isEmpty {
            defaults.removeObject(forKey: Self.storageKey)
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(entries), forKey: Self.storageKey)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) saving the widget ratings queue")
        }
    }
}

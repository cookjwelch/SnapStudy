import Foundation

/// The plain logic behind the App Intents: finding decks by name and wording
/// what Siri says. No AppIntents import, so it is unit tested.
nonisolated enum IntentReplies {
    static let flagOff = "Turn on Siri and Widgets in SnapStudy's Labs settings."
    static let noSnapshot = "Open SnapStudy once so I can see your cards."
    static let coldCallOff = "Turn on Cold Call in Labs settings first."
    static let conceptMapOff = "Turn on Concept Map in Labs settings first."

    /// The other Labs flags, mirrored into the App Group by the app.
    static var coldCallEnabled: Bool { AppGroup.defaults?.bool(forKey: LabsKey.coldCall) ?? false }
    static var conceptMapEnabled: Bool { AppGroup.defaults?.bool(forKey: LabsKey.conceptMap) ?? false }

    /// True when the Siri and Widgets Labs flag is on (read from the shared App Group).
    static var isEnabled: Bool {
        AppGroup.siriAndWidgetsEnabled
    }

    /// Decks whose title contains the text, ignoring case, so "fixed income"
    /// finds "Fixed Income Module 9". Empty text matches every deck.
    static func decks(matching text: String, in decks: [DeckSummary]) -> [DeckSummary] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return decks }
        return decks.filter { $0.title.localizedCaseInsensitiveContains(text) }
    }

    /// "You have 14 cards due, 6 in Fixed Income."
    static func dueCount(_ snapshot: StudySnapshot?) -> String {
        guard let snapshot else { return noSnapshot }
        let count = snapshot.dueCount
        guard count > 0 else { return "You're all caught up. No cards are due." }
        let cards = count == 1 ? "1 card" : "\(count) cards"
        let busiest = snapshot.decks.filter { $0.dueCount > 0 }.max { $0.dueCount < $1.dueCount }
        guard let busiest else { return "You have \(cards) due." }
        if busiest.dueCount == count {
            return count == 1 ? "You have 1 card due, in \(busiest.title)." : "You have \(cards) due, all in \(busiest.title)."
        }
        return "You have \(cards) due, \(busiest.dueCount) in \(busiest.title)."
    }

    /// What Siri says while opening a review.
    static func startReview(deckTitle: String?, dueCount: Int) -> String {
        let name = deckTitle ?? "your review"
        if dueCount > 0 {
            return "Opening \(name): \(dueCount == 1 ? "1 card" : "\(dueCount) cards") due."
        }
        if let deckTitle {
            return "Nothing is due in \(deckTitle), so here's a practice round."
        }
        return "Nothing is due, so here's a practice round of all your cards."
    }
}

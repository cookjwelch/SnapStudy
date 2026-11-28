import AppIntents
import UIKit
import SwiftUI

/// "Quiz me on Fixed Income in SnapStudy": opens a review of that deck's due cards,
/// or of every due card when no deck is named.
struct StartReviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Review"
    static let description = IntentDescription("Opens SnapStudy into a review of a deck's due cards.")
    /// Starts in the background so it can say no without opening the app when
    /// the Labs flag is off, then brings the app forward to show the review.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Deck")
    var deck: DeckEntity?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard IntentReplies.isEnabled else {
            return .result(dialog: "\(IntentReplies.flagOff)")
        }
        // Read the count fresh from the snapshot, in case the deck parameter is old.
        let snapshot = StudySnapshot.load(from: AppGroup.snapshotFile)
        let due = deck.map { picked in snapshot?.decks.first { $0.id == picked.id }?.dueCount ?? picked.dueCount }
            ?? snapshot?.dueCount ?? 0

        // perform() doesn't run on the main actor, so hop there to hand over the route.
        let deckId = deck?.id
        await MainActor.run { AppRouter.shared.pending = .review(deckId: deckId) }
        if systemContext.currentMode.canContinueInForeground {
            try await continueInForeground(nil, alwaysConfirm: false)
        }
        return .result(dialog: "\(IntentReplies.startReview(deckTitle: deck?.title, dueCount: due))")
    }
}

/// "How many cards are due in SnapStudy": answers without opening the app.
struct DueCountIntent: AppIntent {
    static let title: LocalizedStringResource = "Cards Due"
    static let description = IntentDescription("Tells you how many cards are due in each deck.")
    static let supportedModes: IntentModes = .background

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        guard IntentReplies.isEnabled else {
            return .result(dialog: "\(IntentReplies.flagOff)", view: DueCountSnippet(decks: []))
        }
        let snapshot = StudySnapshot.load(from: AppGroup.snapshotFile)
        return .result(dialog: "\(IntentReplies.dueCount(snapshot))",
                       view: DueCountSnippet(decks: snapshot?.decks ?? []))
    }
}

/// "Cold call me on Fixed Income in SnapStudy": opens straight into a Cold Call
/// session with the saved Cold Call settings.
struct ColdCallIntent: AppIntent {
    static let title: LocalizedStringResource = "Cold Call Me"
    static let description = IntentDescription("Opens SnapStudy into a spoken Cold Call quiz.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "Deck")
    var deck: DeckEntity?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        // VoiceOver users don't need either Labs switch: voice-first study is built for them.
        let voiceOverOn = await MainActor.run { UIAccessibility.isVoiceOverRunning }
        guard ColdCallAccess.siriCanColdCall(siriFlag: IntentReplies.isEnabled,
                                             coldCallFlag: IntentReplies.coldCallEnabled,
                                             voiceOverOn: voiceOverOn) else {
            return .result(dialog: "\(IntentReplies.isEnabled ? IntentReplies.coldCallOff : IntentReplies.flagOff)")
        }
        let deckId = deck?.id
        await MainActor.run { AppRouter.shared.pending = .coldCall(deckId: deckId) }
        if systemContext.currentMode.canContinueInForeground {
            try await continueInForeground(nil, alwaysConfirm: false)
        }
        return .result(dialog: "\(deck.map { "Cold calling you on \($0.title)." } ?? "Cold calling you now.")")
    }
}

/// "Open my concept map in SnapStudy".
struct OpenConceptMapIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Concept Map"
    static let description = IntentDescription("Opens the map of how ideas connect across your decks.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard IntentReplies.isEnabled else { return .result(dialog: "\(IntentReplies.flagOff)") }
        guard IntentReplies.conceptMapEnabled else { return .result(dialog: "\(IntentReplies.conceptMapOff)") }
        await MainActor.run { AppRouter.shared.pending = .conceptMap }
        if systemContext.currentMode.canContinueInForeground {
            try await continueInForeground(nil, alwaysConfirm: false)
        }
        return .result(dialog: "Opening your concept map.")
    }
}

/// The small card Siri shows under its answer: due cards per deck.
struct DueCountSnippet: View {
    let decks: [DeckSummary]

    var body: some View {
        let due = decks.filter { $0.dueCount > 0 }.sorted { $0.dueCount > $1.dueCount }.prefix(5)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(due)) { deck in
                HStack {
                    Text(deck.title).lineLimit(1)
                    Spacer()
                    Text("\(deck.dueCount)").bold().monospacedDigit()
                }
            }
        }
        .padding()
    }
}

/// The Siri phrases. Apple requires the app name in every phrase.
struct SnapStudyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartReviewIntent(),
            phrases: [
                "Quiz me on \(\.$deck) in \(.applicationName)",
                "Study \(\.$deck) in \(.applicationName)",
                "Start my \(.applicationName) review",
            ],
            shortTitle: "Start Review",
            systemImageName: "rectangle.stack"
        )
        AppShortcut(
            intent: DueCountIntent(),
            phrases: [
                "How many cards are due in \(.applicationName)",
            ],
            shortTitle: "Cards Due",
            systemImageName: "number.circle"
        )
        AppShortcut(
            intent: ColdCallIntent(),
            phrases: [
                "Cold call me in \(.applicationName)",
                "Cold call me on \(\.$deck) in \(.applicationName)",
            ],
            shortTitle: "Cold Call Me",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: OpenConceptMapIntent(),
            phrases: [
                "Open my concept map in \(.applicationName)",
                "Show my \(.applicationName) concept map",
            ],
            shortTitle: "Concept Map",
            systemImageName: "point.3.connected.trianglepath.dotted"
        )
    }
}

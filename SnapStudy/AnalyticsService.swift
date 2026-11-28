import Foundation
import FirebaseAnalytics

/// The plain rules behind the analytics events. No Firebase, so they are unit tested.
nonisolated enum AnalyticsRules {
    /// Whole days from the install date to now, never negative.
    static func daysSinceInstall(installDate: Date, now: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: installDate)
        let end = calendar.startOfDay(for: now)
        return max(calendar.dateComponents([.day], from: start, to: end).day ?? 0, 0)
    }

    /// `active_day` is logged once per calendar day, the first time the app comes forward.
    static func shouldLogActiveDay(lastLoggedDay: String?, today: String) -> Bool {
        lastLoggedDay != today
    }

    /// How many drafts the person changed, and how many they removed, before saving.
    /// Only numbers leave the phone, never the card text.
    static func draftChanges(original: [(id: UUID, front: String, back: String)],
                             current: [(id: UUID, front: String, back: String)]) -> (edited: Int, removed: Int) {
        let originalById = Dictionary(uniqueKeysWithValues: original.map { ($0.id, $0) })
        let currentIds = Set(current.map(\.id))
        let removed = original.filter { !currentIds.contains($0.id) }.count
        let edited = current.filter { card in
            guard let before = originalById[card.id] else { return false }
            return before.front != card.front || before.back != card.back
        }.count
        return (edited, removed)
    }
}

/// Why card generation failed. The raw value is what gets logged.
nonisolated enum GenerationFailureReason: String {
    case notEnoughText = "not_enough_text"
    case badResponse = "bad_response"
    case network
    case limitReached = "limit_reached"
}

/// Where a finished review session came from.
nonisolated enum ReviewSource: String, CaseIterable {
    case app
    case widget
    case coldCall = "cold_call"
    case siri
}

/// Every analytics event goes through here, so names and parameters live in one file.
/// Never pass card text, deck titles, emails or recognized text.
nonisolated enum AnalyticsService {
    static let enabledKey = "analytics.enabled"
    private static let installDateKey = "analytics.installDate"
    private static let lastActiveDayKey = "analytics.lastActiveDay"

    /// Call once at launch: remember the install date and apply the person's opt-out choice.
    static func configure(defaults: UserDefaults = .standard) {
        if defaults.object(forKey: installDateKey) == nil {
            defaults.set(Date.now, forKey: installDateKey)
        }
        apply(enabled: isEnabled(defaults))
    }

    /// On unless the person turned it off in Settings.
    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    static func apply(enabled: Bool) {
        Analytics.setAnalyticsCollectionEnabled(enabled)
    }

    // MARK: - Events

    static func deckCreated(pageCount: Int, cardCount: Int, cardsEdited: Int, cardsRemoved: Int, isGuest: Bool) {
        Analytics.logEvent("deck_created", parameters: [
            "page_count": pageCount, "card_count": cardCount,
            "cards_edited": cardsEdited, "cards_removed": cardsRemoved, "is_guest": isGuest,
        ])
    }

    static func generationFailed(_ reason: GenerationFailureReason) {
        Analytics.logEvent("generation_failed", parameters: ["reason": reason.rawValue])
    }

    static func reviewCompleted(cardsReviewed: Int, againCount: Int, source: ReviewSource) {
        guard cardsReviewed > 0 else { return }
        Analytics.logEvent("review_completed", parameters: [
            "cards_reviewed": cardsReviewed, "again_count": againCount, "source": source.rawValue,
        ])
    }

    static func accountUpgraded(decksAtUpgrade: Int) {
        Analytics.logEvent("account_upgraded", parameters: ["decks_at_upgrade": decksAtUpgrade])
    }

    static func cardFlagged(reason: String) {
        Analytics.logEvent("card_flagged", parameters: ["reason": reason])
    }

    /// The retention signal: once per calendar day, with how long ago the app was installed.
    static func logActiveDayIfNeeded(now: Date = .now, defaults: UserDefaults = .standard) {
        let today = UsageRules.dayKey(for: now)
        guard AnalyticsRules.shouldLogActiveDay(lastLoggedDay: defaults.string(forKey: lastActiveDayKey), today: today) else { return }
        defaults.set(today, forKey: lastActiveDayKey)
        let installed = defaults.object(forKey: installDateKey) as? Date ?? now
        Analytics.logEvent("active_day", parameters: [
            "days_since_install": AnalyticsRules.daysSinceInstall(installDate: installed, now: now),
        ])
    }
}

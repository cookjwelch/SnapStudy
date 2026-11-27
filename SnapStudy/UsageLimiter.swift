import Foundation
import FirebaseAuth
import FirebaseFirestore

/// The three kinds of AI request that count against a person's daily limit.
/// The raw value is the field name in users/{uid}/usage/{yyyy-MM-dd}.
nonisolated enum UsageKind: String, CaseIterable {
    case deckGeneration = "deckGenerations"
    case conceptMapBuild = "conceptMapBuilds"
    case coldCallGrade = "coldCallGrades"

    var limit: Int {
        switch self {
        case .deckGeneration: BetaConfig.deckGenerationsPerDay
        case .conceptMapBuild: BetaConfig.conceptMapBuildsPerDay
        case .coldCallGrade: BetaConfig.coldCallGradesPerDay
        }
    }

    /// What the person sees when they hit the limit.
    var limitMessage: String {
        let what: String
        switch self {
        case .deckGeneration: what = "\(limit) new decks"
        case .conceptMapBuild: what = "\(limit) concept map builds"
        case .coldCallGrade: what = "\(limit) cold call answers"
        }
        return "You've hit today's limit of \(what). It resets at midnight."
    }
}

/// The date and counting rules, with no Firebase, so they are unit tested.
nonisolated enum UsageRules {
    /// The document id for a day, like "2026-12-03", in the person's own time zone,
    /// so "resets at midnight" means their midnight.
    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Another request is allowed while the count is under the limit.
    static func isAllowed(used: Int, limit: Int) -> Bool {
        used < limit
    }
}

/// Counts each AI request against the daily limit, inside a Firestore transaction so
/// two requests at once can't both slip under the limit. Reviewing existing cards never counts.
nonisolated enum UsageLimiter {
    struct LimitReached: LocalizedError {
        let kind: UsageKind
        var errorDescription: String? { kind.limitMessage }
    }

    private static let limitDomain = "SnapStudyUsageLimit"

    /// Call right before an AI request. Throws `LimitReached` when today's limit is used up.
    /// If the count itself can't be checked (offline, or the rules aren't updated yet),
    /// the request goes ahead: App Check still protects the quota, and a broken counter
    /// should never stop someone from studying.
    static func consume(_ kind: UsageKind, now: Date = .now) async throws {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let db = Firestore.firestore()
        let day = db.collection("users").document(uid)
            .collection("usage").document(UsageRules.dayKey(for: now))
        let field = kind.rawValue
        let limit = kind.limit
        do {
            _ = try await db.runTransaction { transaction, errorPointer in
                let snapshot: DocumentSnapshot
                do {
                    snapshot = try transaction.getDocument(day)
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
                let used = snapshot.data()?[field] as? Int ?? 0
                guard UsageRules.isAllowed(used: used, limit: limit) else {
                    errorPointer?.pointee = NSError(domain: limitDomain, code: 1)
                    return nil
                }
                transaction.setData([field: used + 1], forDocument: day, merge: true)
                return nil
            }
        } catch let error as NSError where error.domain == limitDomain {
            throw LimitReached(kind: kind)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) checking the daily AI limit, letting the request through")
        }
    }
}

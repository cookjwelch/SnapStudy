import Testing
import Foundation
@testable import SnapStudy

struct CardFlagTests {
    @Test func fourReasonsWithTheSpecifiedWords() {
        #expect(FlagReason.allCases.map(\.title) == ["Wrong answer", "Unclear question", "Duplicate", "Not useful"])
    }

    @Test func reasonsAreLoggedAsFixedWords() {
        #expect(FlagReason.allCases.map(\.rawValue) == ["wrong_answer", "unclear_question", "duplicate", "not_useful"])
    }

    @Test func feedbackHasTheFieldsTheRulesExpect() throws {
        let feedback = CardFeedback(uid: "u1", deckId: "d1", cardId: "c1", reason: "wrong_answer",
                                    front: "Q", back: "A", createdAt: Date(timeIntervalSince1970: 0), appVersion: "1.0 (1)")
        let data = try JSONEncoder().encode(feedback)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        #expect(Set(object.keys) == ["uid", "deckId", "cardId", "reason", "front", "back", "createdAt", "appVersion"])
    }

    @Test func flagFieldsAreOptionalSoOlderCardsStillWork() {
        // Cards saved before flags existed have neither field, and new cards start unflagged.
        let card = Card(id: nil, deckId: "d", front: "Q", back: "A")
        #expect(card.flaggedAt == nil)
        #expect(card.flagReason == nil)
    }
}

import Testing
import Foundation
@testable import SnapStudy

struct ColdCallPolicyTests {
    func grade(_ verdict: ColdCallVerdict, _ rating: Rating, followUp: String = "") -> ColdCallGrade {
        ColdCallGrade(verdict: verdict, rating: rating, feedback: "Feedback.", followUp: followUp)
    }

    @Test func emptyOrGiveUpAnswersSkipTheAI() {
        #expect(ColdCallPolicy.isGiveUp(""))
        #expect(ColdCallPolicy.isGiveUp("   "))
        #expect(ColdCallPolicy.isGiveUp("I don't know"))
        #expect(ColdCallPolicy.isGiveUp("Um, I don’t know."))
        #expect(ColdCallPolicy.isGiveUp("no idea"))
        #expect(ColdCallPolicy.isGiveUp("Pass."))
        #expect(ColdCallPolicy.isGiveUp("skip"))
    }

    @Test func realAnswersAreNotGiveUps() {
        #expect(!ColdCallPolicy.isGiveUp("It's the present value of future cash flows minus the investment"))
        #expect(!ColdCallPolicy.isGiveUp("You pass the cost on to customers through higher prices"))
        #expect(!ColdCallPolicy.isGiveUp("I don't know the exact formula, but it discounts future profits by the cost of capital"))
    }

    @Test func giveUpIsAgainAndReadsTheAnswer() {
        let result = ColdCallPolicy.giveUpGrade(referenceAnswer: "Fixed costs divided by contribution margin.")
        #expect(result.rating == .again)
        #expect(result.feedback.contains("Fixed costs divided by contribution margin."))
        #expect(result.followUp.isEmpty)
    }

    @Test func incorrectAlwaysBecomesAgain() {
        let result = ColdCallPolicy.finalize(grade(.incorrect, .good), followUpAlreadyAsked: false)
        #expect(result.rating == .again)
    }

    @Test func partialIsLoweredToHard() {
        #expect(ColdCallPolicy.finalize(grade(.partial, .easy), followUpAlreadyAsked: false).rating == .hard)
        #expect(ColdCallPolicy.finalize(grade(.partial, .good), followUpAlreadyAsked: false).rating == .hard)
        #expect(ColdCallPolicy.finalize(grade(.partial, .again), followUpAlreadyAsked: false).rating == .again)
    }

    @Test func afterAFollowUpTheBestIsHardAndNoSecondFollowUp() {
        let result = ColdCallPolicy.finalize(grade(.correct, .easy, followUp: "Why?"), followUpAlreadyAsked: true)
        #expect(result.rating == .hard)
        #expect(result.followUp.isEmpty)
        #expect(!ColdCallPolicy.shouldAskFollowUp(result, followUpAlreadyAsked: true))
    }

    @Test func correctFirstTryKeepsTheModelsRating() {
        #expect(ColdCallPolicy.finalize(grade(.correct, .easy), followUpAlreadyAsked: false).rating == .easy)
        #expect(ColdCallPolicy.finalize(grade(.correct, .good), followUpAlreadyAsked: false).rating == .good)
    }

    @Test func followUpOnlyForVagueOrPartialAnswers() {
        #expect(ColdCallPolicy.shouldAskFollowUp(grade(.vague, .hard, followUp: "Which cash flows?"), followUpAlreadyAsked: false))
        #expect(ColdCallPolicy.shouldAskFollowUp(grade(.partial, .hard, followUp: "And the rate?"), followUpAlreadyAsked: false))
        #expect(!ColdCallPolicy.shouldAskFollowUp(grade(.correct, .good, followUp: "Bonus?"), followUpAlreadyAsked: false))
        #expect(!ColdCallPolicy.shouldAskFollowUp(grade(.vague, .hard, followUp: ""), followUpAlreadyAsked: false))
    }

    @Test func recognitionHintsKeepJargonWithoutDuplicates() {
        let hints = ColdCallPolicy.recognitionHints(
            answer: "Duration measures a bond's sensitivity to changes in interest rates, which convexity refines.",
            concept: "Duration"
        )
        #expect(hints.first == "Duration")
        #expect(hints.contains("sensitivity"))
        #expect(hints.contains("convexity"))
        #expect(hints.filter { $0.lowercased() == "duration" }.count == 1)
        #expect(!hints.contains("which"))
        #expect(hints.allSatisfy { $0.count >= 5 })
    }

    @Test func recognitionHintsRespectTheLimit() {
        let answer = "alpha bravo charlie delta echoes foxtrot golfer hotel india juliet"
        #expect(ColdCallPolicy.recognitionHints(answer: answer, limit: 3).count == 3)
    }

    func card(_ id: String, dueInDays: Double, interval: Int = 1, reviewed: Bool = true) -> Card {
        var card = Card(id: id, deckId: "deck", front: "Q \(id)", back: "A")
        card.dueDate = Date(timeIntervalSince1970: 1_800_000_000 + dueInDays * 86_400)
        card.interval = interval
        card.lastReviewed = reviewed ? Date(timeIntervalSince1970: 1_799_000_000) : nil
        return card
    }

    @Test func queueTakesDueCardsFirstThenWeakestWithoutDuplicates() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cards = [
            card("strong", dueInDays: 5, interval: 30),
            card("dueLater", dueInDays: -1),
            card("weak", dueInDays: 3, interval: 2),
            card("dueFirst", dueInDays: -4),
            card("dueFirst", dueInDays: -4),
        ]
        let queue = ColdCallPolicy.queue(from: cards, length: 3, now: now)
        #expect(queue.map(\.id) == ["dueFirst", "dueLater", "weak"])
    }

    @Test func scheduleBadgeSaysTheNextInterval() {
        #expect(ColdCallPolicy.scheduleBadge(for: "6 days") == "Back in 6 days")
        #expect(ColdCallPolicy.scheduleBadge(for: "10 min") == "Back in 10 minutes")
    }

    @Test func conceptQueueStartsWithItsOwnCardsThenFillsFromNeighbors() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let own = [card("own1", dueInDays: 2), card("own2", dueInDays: 3)]
        let neighbors = [card("own1", dueInDays: 2), card("dueNeighbor", dueInDays: -1), card("weakNeighbor", dueInDays: 4, interval: 1)]
        let queue = ColdCallPolicy.queue(from: own, fillingWith: neighbors, length: 3, now: now)
        #expect(queue.map(\.id) == ["own1", "own2", "dueNeighbor"])
    }

    @Test func historyKeepsTheNewestThreeWordingsWithoutRepeats() {
        var history = ColdCallPolicy.remembering("What is duration?", in: nil)
        history = ColdCallPolicy.remembering("Why does duration matter?", in: history)
        history = ColdCallPolicy.remembering("  what is DURATION?  ", in: history)
        #expect(history == ["Why does duration matter?", "what is DURATION?"])
        history = ColdCallPolicy.remembering("Define duration.", in: history)
        history = ColdCallPolicy.remembering("Walk me through duration.", in: history)
        #expect(history == ["what is DURATION?", "Define duration.", "Walk me through duration."])
        #expect(ColdCallPolicy.remembering("   ", in: history) == history)
    }

    @Test func fallbackUsesTheLastNaturalWordingThenTheCard() {
        var plain = card("c1", dueInDays: 0)
        #expect(ColdCallPolicy.fallbackQuestion(for: plain) == plain.front)
        plain.recentQuestions = ["Older wording?", "Newest wording?"]
        #expect(ColdCallPolicy.fallbackQuestion(for: plain) == "Newest wording?")
    }

    @Test func wordingThatUsesTheAnswersKeyWordsLeaks() {
        let question = "What does the EOQ formula minimize?"
        let answer = "The total of ordering costs and holding costs for inventory."
        // Sass with a clue in it gives the answer away.
        #expect(ColdCallPolicy.leaksAnswer("Come on, genius: what does EOQ minimize, besides your holding costs?",
                                           question: question, answer: answer))
        // A different form of the same word still counts ("inventories" vs "inventory").
        #expect(ColdCallPolicy.leaksAnswer("What do inventories have to do with EOQ?", question: question, answer: answer))
        // Attitude without a clue is fine.
        #expect(!ColdCallPolicy.leaksAnswer("Alright, superstar: what exactly does the EOQ formula minimize?",
                                            question: question, answer: answer))
    }

    @Test func wordsAlreadyInTheQuestionDontCountAsLeaks() {
        // "Present value" is in the question, so repeating it gives nothing away.
        #expect(!ColdCallPolicy.leaksAnswer("Quick one: how do you work out a present value?",
                                            question: "How do you calculate present value?",
                                            answer: "Discount future cash flows back to today's value at the required rate."))
        #expect(ColdCallPolicy.leaksAnswer("How do you discount your way to a present value?",
                                           question: "How do you calculate present value?",
                                           answer: "Discount future cash flows back to today's value at the required rate."))
    }

    @Test func fallbackSkipsSavedWordingsThatLeak() {
        var card = card("c2", dueInDays: 0)
        card.front = "What is working capital?"
        card.back = "Current assets minus current liabilities."
        card.recentQuestions = ["Define working capital for me.", "Is working capital just liabilities subtracted from assets?"]
        #expect(ColdCallPolicy.fallbackQuestion(for: card) == "Define working capital for me.")
        card.recentQuestions = ["Is working capital just liabilities subtracted from assets?"]
        #expect(ColdCallPolicy.fallbackQuestion(for: card) == "What is working capital?")
    }
}

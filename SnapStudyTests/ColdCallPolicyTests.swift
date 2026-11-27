import Testing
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
}

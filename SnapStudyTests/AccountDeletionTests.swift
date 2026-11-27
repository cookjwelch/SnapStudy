import Testing
@testable import SnapStudy

struct AccountDeletionTests {
    @Test func everyCollectionTheAppWritesIsDeleted() {
        for name in ["decks", "cards", "reviews", "conceptMaps", "usage"] {
            #expect(DeletionPlan.collections.contains(name))
        }
    }

    @Test func batchesStayWithinFirestoresLimit() {
        #expect(DeletionPlan.batchLimit <= 500)
    }

    @Test func onlyTheExactWordConfirms() {
        #expect(DeletionPlan.canConfirm(typed: "DELETE"))
        #expect(DeletionPlan.canConfirm(typed: " DELETE "))
        #expect(!DeletionPlan.canConfirm(typed: "delete"))
        #expect(!DeletionPlan.canConfirm(typed: "DELET"))
        #expect(!DeletionPlan.canConfirm(typed: ""))
    }
}

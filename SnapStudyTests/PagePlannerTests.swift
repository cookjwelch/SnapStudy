import Testing
@testable import SnapStudy

struct PagePlannerTests {
    let longText = String(repeating: "Opportunity cost is the value of the next best alternative. ", count: 3)

    @Test func textHeavyPagesStayText() {
        let plan = PagePlanner.plan(pageTexts: [longText, longText])
        #expect(plan.imagePageIndexes.isEmpty)
        #expect(plan.textMaterial.contains("--- Page 1 ---"))
        #expect(plan.textMaterial.contains("--- Page 2 ---"))
    }

    @Test func nearlyEmptyPageIsSentAsImage() {
        let plan = PagePlanner.plan(pageTexts: [longText, "Figure 2", ""])
        #expect(plan.imagePageIndexes == [1, 2])
        #expect(plan.textMaterial.contains("--- Page 2 (diagram, sent as image) ---\nFigure 2"))
        #expect(plan.textMaterial.contains("--- Page 3 (diagram, sent as image) ---"))
    }

    @Test func onlyFiveImagesAreSent() {
        let plan = PagePlanner.plan(pageTexts: Array(repeating: "", count: 8))
        #expect(plan.imagePageIndexes == [0, 1, 2, 3, 4])
    }
}

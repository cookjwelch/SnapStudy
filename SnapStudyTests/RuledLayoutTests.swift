import Testing
import Foundation
@testable import SnapStudy

struct RuledLayoutTests {
    @Test func eachLineTakesExactlyOneRuleSpacing() {
        // An 18 pt system font is about 21.5 pt tall, so 12.5 pt goes between lines.
        let spacing = RuledLayout.lineSpacing(ruleSpacing: 34, lineHeight: 21.5)
        #expect(spacing == 12.5)
        #expect(21.5 + spacing == 34)
    }

    @Test func spacingIsNeverNegative() {
        #expect(RuledLayout.lineSpacing(ruleSpacing: 34, lineHeight: 40) == 0)
        #expect(RuledLayout.textTopPadding(ruleSpacing: 34, lineHeight: 40) == 0)
    }

    /// The first line's bottom lands just above the first rule, and every later line
    /// lands just above the next one.
    @Test func everyLineRestsJustAboveARule() {
        let rule: CGFloat = 34
        let line: CGFloat = 21.5
        let top = RuledLayout.textTopPadding(ruleSpacing: rule, lineHeight: line)
        let gap = RuledLayout.lineSpacing(ruleSpacing: rule, lineHeight: line)
        let rules = RuledLayout.ruleOffsets(height: 200, spacing: rule)
        for index in 0..<4 {
            let lineBottom = top + CGFloat(index) * (line + gap) + line
            #expect(abs(rules[index] - lineBottom - RuledLayout.gapAboveRule) < 0.001)
        }
    }

    @Test func rulesStartOneSpacingDownAndStayInside() {
        #expect(RuledLayout.ruleOffsets(height: 100, spacing: 34) == [34, 68])
        #expect(RuledLayout.ruleOffsets(height: 20, spacing: 34).isEmpty)
        #expect(RuledLayout.ruleOffsets(height: 100, spacing: 0).isEmpty)
    }
}

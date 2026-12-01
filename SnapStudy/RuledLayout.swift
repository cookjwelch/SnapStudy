import Foundation

/// The math behind the ruled lines on an Index Card card, kept in plain Swift so it
/// is unit tested. Each line of answer text takes exactly one rule spacing, so the
/// text sits on the rules like handwriting on a real index card.
nonisolated enum RuledLayout {
    /// Points between rules at the default text size. Views scale it with Dynamic Type.
    static let defaultSpacing: CGFloat = 34
    /// How far above a rule the bottom of a line of text sits, so letters with
    /// descenders (g, p, y) rest on the rule instead of crossing it.
    static let gapAboveRule: CGFloat = 3

    /// The extra space SwiftUI adds between lines, so each line of text plus that
    /// space adds up to one rule spacing. Never negative.
    static func lineSpacing(ruleSpacing: CGFloat, lineHeight: CGFloat) -> CGFloat {
        max(0, ruleSpacing - lineHeight)
    }

    /// Padding above the first line of text, so its bottom lands just above the first rule.
    static func textTopPadding(ruleSpacing: CGFloat, lineHeight: CGFloat) -> CGFloat {
        max(0, ruleSpacing - lineHeight - gapAboveRule)
    }

    /// Where to draw the rules in an area of `height` points: one every `spacing`
    /// points, starting one spacing down from the top. Nothing for a bad spacing.
    static func ruleOffsets(height: CGFloat, spacing: CGFloat) -> [CGFloat] {
        guard spacing > 0, height >= spacing else { return [] }
        return Array(stride(from: spacing, through: height, by: spacing))
    }
}

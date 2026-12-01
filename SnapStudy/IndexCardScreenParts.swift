import SwiftUI

// The Index Card pieces of the home, review and Cold Call screens. The screens keep
// all their logic and only swap these in when the theme is Index Card.

// MARK: - Home

/// Index Card only: the brand band under the navigation bar with "Today" and the
/// due card. Other looks leave the list as it is.
struct IndexCardHomeBand: ViewModifier {
    let count: Int
    let canColdCall: Bool
    let onStart: () -> Void
    let onColdCall: () -> Void
    /// False at the largest text sizes, where the band scrolls inside the list.
    var pinned = true
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isIndexCard {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    if pinned {
                        IndexCardDueBand(count: count, canColdCall: canColdCall, onStart: onStart, onColdCall: onColdCall)
                    }
                }
                // The navigation bar turns blue too, so the band reads as one piece.
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(theme.headerBackground, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        } else {
            content
        }
    }
}

/// "Today", then a ruled card with the big due count and the Start review and
/// Cold call me buttons.
struct IndexCardDueBand: View {
    let count: Int
    let canColdCall: Bool
    let onStart: () -> Void
    let onColdCall: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 28
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 44

    /// Side by side normally, stacked at the largest text sizes.
    private var buttonLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Today")
                .font(.system(size: titleSize, weight: .heavy))
                .foregroundStyle(theme.textOnHeader)
                .accessibilityAddTraits(.isHeader)
            RuledCard {
                if count == 0 {
                    Label("All caught up for today", systemImage: "checkmark.circle.fill")
                        .font(theme.text(.headline, weight: .bold))
                        .foregroundStyle(theme.success)
                        // Without this, VoiceOver reads the checkmark icon as "Selected".
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("All caught up for today")
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(count)")
                            .font(.system(size: numberSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(theme.textAccent)
                            .contentTransition(.numericText())
                        Text(count == 1 ? "card due today" : "cards due today")
                            .font(theme.text(.body))
                            .foregroundStyle(theme.textSecondary)
                    }
                    // Read as one phrase: "4, cards due today".
                    .accessibilityElement(children: .combine)
                }
            } ruled: {
                if count > 0 || canColdCall {
                    buttonLayout {
                        if count > 0 {
                            Button("Start review", action: onStart)
                                .themedPrimaryButton()
                        }
                        if canColdCall {
                            Button("Cold call me", action: onColdCall)
                                .themedSecondaryButton()
                                .accessibilityHint("A professor asks you questions out loud and grades your spoken answers.")
                        }
                    }
                    .padding(.top, 14)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 20)
        .background(theme.headerBackground)
    }
}

// MARK: - Review

/// One side of the Index Card flashcard. The front shows the question over empty
/// ruled lines; the back adds the ANSWER label and the answer on the rules.
struct IndexCardFace: View {
    let card: Card
    let showsAnswer: Bool
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// About four rules, so the front still looks like a blank index card.
    @ScaledMetric(relativeTo: .body) private var ruledHeight: CGFloat = 136

    var body: some View {
        // At the largest text sizes the rules are hidden, so no blank ruled area is kept.
        RuledCard(minRuledHeight: dynamicTypeSize.isAccessibilitySize ? 0 : ruledHeight) {
            IndexCardLabel("QUESTION", kind: .question)
            Text(card.front)
                .font(theme.display(24, relativeTo: .title2, weight: .bold))
                .tracking(-0.3)
                .foregroundStyle(theme.textPrimary)
                // Never cut a long question off; the card grows instead.
                .fixedSize(horizontal: false, vertical: true)
                // Room on the right for the pencil and flag in the corner.
                .padding(.trailing, 56)
        } ruled: {
            // The question side lays the answer out invisibly, so both sides are exactly
            // the same height: the flip never changes the card's size, and the pencil
            // in the corner lines up on both sides.
            // At the largest text sizes only the side that's up is shown, so the
            // question side skips the invisible answer.
            if showsAnswer || !dynamicTypeSize.isAccessibilitySize {
                Group {
                    IndexCardLabel("ANSWER", kind: .answer)
                        .ruledRow()
                    RuledText(card.back)
                }
                .opacity(showsAnswer ? 1 : 0)
                .accessibilityHidden(!showsAnswer)
            }
        }
    }
}

// MARK: - Cold Call

/// The top of the Index Card Cold Call screen: the progress dots, with the current
/// one wider, and a chip with the professor's tone. Drawn with the on-brand theme,
/// where the text color is white.
struct IndexCardColdCallTopBar: View {
    let total: Int
    let current: Int
    let tone: ColdCallTone
    @Environment(\.theme) private var theme

    var body: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(0..<total, id: \.self) { index in
                    Capsule()
                        .fill(theme.textPrimary.opacity(index <= current ? 1 : 0.35))
                        .frame(width: index == current ? 22 : 8, height: 8)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Question \(current + 1) of \(total)")
            Spacer()
            Text(tone.rawValue)
                .font(theme.text(.subheadline, weight: .bold))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(theme.textPrimary.opacity(0.18), in: .capsule)
                .accessibilityLabel("\(tone.rawValue) professor")
        }
        .animation(.easeInOut(duration: 0.2), value: current)
    }
}

// MARK: - Previews

#if DEBUG
private let previewCard = Card(id: "preview", deckId: "deck",
                               front: "What does duration measure for a bond?",
                               back: "How sensitive the bond's price is to a change in interest rates, measured in years.")

private struct IndexCardFacePreview: View {
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 24) {
            IndexCardFace(card: previewCard, showsAnswer: false)
            IndexCardFace(card: previewCard, showsAnswer: true)
        }
        .padding(20)
        .frame(maxHeight: .infinity)
        .background(theme.background)
    }
}

#Preview("Review card light") {
    IndexCardFacePreview()
        .environment(\.theme, .indexCard)
        .preferredColorScheme(.light)
}

#Preview("Review card long text") {
    IndexCardFace(card: Card(id: "long", deckId: "deck",
                             front: "How does drastically increasing sample size affect hypothesis testing and statistical significance, even when the real effect is tiny?",
                             back: "A huge sample makes even a trivial difference statistically significant, so a small p-value no longer means the effect matters in practice. Check the effect size, not just the p-value."),
                  showsAnswer: true)
        .padding(20)
        .environment(\.theme, .indexCard)
}

#Preview("Review card dark") {
    IndexCardFacePreview()
        .environment(\.theme, .indexCardNight)
        .preferredColorScheme(.dark)
}
#endif

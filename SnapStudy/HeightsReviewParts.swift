import SwiftUI

// The pieces of the review screen in the Heights look. ReviewView keeps all the
// session logic and only swaps these in when the theme isn't Classic.

/// The maroon band: close button, deck name, "3 / 12" and the gold progress bar.
struct HeightsReviewHeader: View {
    let title: String
    /// Which card is showing and how many there are. Nil once the session is done.
    let position: (current: Int, total: Int)?
    let reviewed: Int
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var titleView: some View {
        Text(title)
            .font(theme.display(20, relativeTo: .headline, weight: .bold))
            // Long practice titles wrap to more lines instead of being cut off.
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
            .minimumScaleFactor(0.85)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(theme.text(.body, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(theme.textOnHeader.opacity(0.14), in: Circle())
                }
                .accessibilityLabel("Close")
                Spacer()
                if let position {
                    Text("\(position.current) / \(position.total)")
                        .font(theme.text(.subheadline, weight: .semibold))
                        .monospacedDigit()
                        .accessibilityLabel("Card \(position.current) of \(position.total)")
                }
            }
            // The deck name sits centered over the row, clear of the button and the count.
            // At the largest text sizes it gets its own line below the row instead.
            .overlay {
                if !dynamicTypeSize.isAccessibilitySize {
                    titleView.padding(.horizontal, 64)
                }
            }
            if dynamicTypeSize.isAccessibilitySize {
                titleView
            }
            // Shown full when the session is done, so the band keeps its height.
            HeightsProgressBar(fraction: position.map { Double(reviewed) / Double(max($0.total, 1)) } ?? 1)
                .accessibilityElement()
                .accessibilityLabel("Progress")
                .accessibilityValue(position.map { "\(reviewed) of \($0.total) reviewed" } ?? "Done")
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 18)
        .themedHeader()
    }
}

/// A 6 pt bar: a faint white track with a light gold fill and round ends.
struct HeightsProgressBar: View {
    let fraction: Double
    @Environment(\.theme) private var theme

    var body: some View {
        Capsule()
            .fill(theme.textOnHeader.opacity(0.22))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(theme.accentOnPrimary)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 6)
            .animation(.easeInOut(duration: 0.25), value: fraction)
    }
}

/// One side of the Heights flashcard. The front shows the question; the back
/// shows the question again, a divider, and the answer, as in the mockup.
struct HeightsCardFace: View {
    let card: Card
    let showsAnswer: Bool
    @Environment(\.theme) private var theme
    /// 18 pt answer text that still grows with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var answerSize: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ThemedSectionLabel("QUESTION")
            Text(card.front)
                .font(theme.display(26, relativeTo: .title))
                .lineSpacing(6)     // about 1.25 line height
                .foregroundStyle(theme.textPrimary)
            if showsAnswer {
                Rectangle()
                    .fill(theme.surfaceBorder)
                    .frame(height: 1)
                    .padding(.vertical, 4)
                ThemedSectionLabel("ANSWER")
                Text(card.back)
                    .font(.system(size: answerSize))
                    .lineSpacing(8)     // about 1.45 line height
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
        .padding(.top, 28)
        .padding(.horizontal, 24)
        .padding(.bottom, 30)
        .themedCard(showsTopBar: true)
    }
}

/// A bright glint that sweeps along the card's gold top bar after a good answer.
/// Each change of `trigger` plays it once (about 0.4 seconds).
struct HeightsShimmer: View {
    let trigger: Int
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [.clear, theme.accentOnPrimary, .white.opacity(0.9), theme.accentOnPrimary, .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: proxy.size.width * 0.4, height: 6)
                .keyframeAnimator(initialValue: -0.5, trigger: trigger) { glint, position in
                    // Starts off the left edge and ends off the right, so it is
                    // invisible before and after the sweep.
                    glint.offset(x: proxy.size.width * position)
                } keyframes: { _ in
                    LinearKeyframe(1.1, duration: 0.4)
                }
        }
        .clipShape(.rect(cornerRadius: theme.cardRadius))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The finished screen: a gold seal, the title in the display serif and a Done button.
struct HeightsSessionComplete: View {
    let title: String
    let message: String
    let onDone: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 72))
                .foregroundStyle(theme.isIndexCard ? theme.success : theme.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(theme.display(30, relativeTo: .largeTitle, weight: .bold))
                .foregroundStyle(theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(theme.body(.body))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button(action: onDone) {
                Text("Done").frame(maxWidth: .infinity)
            }
            .themedPrimaryButton()
        }
    }
}

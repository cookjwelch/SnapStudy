import SwiftUI
import UIKit

// The building blocks of the Index Card look, built once and reused on every screen.
// Each one reads its colors and fonts from the theme, never from inline values.

// MARK: - Labels

/// The small capital labels: QUESTION in brand blue, ANSWER in red ink, and
/// section labels like YOUR DECKS. 12 pt bold with about 0.14 em of letter spacing.
struct IndexCardLabel: View {
    enum Kind {
        case question, answer, section
    }

    let text: String
    var kind: Kind = .section
    @Environment(\.theme) private var theme

    init(_ text: String, kind: Kind = .section) {
        self.text = text
        self.kind = kind
    }

    var body: some View {
        Text(text)
            .font(theme.text(.caption, weight: .bold))
            .tracking(1.7)
            .foregroundStyle(kind == .answer ? theme.answerLabel : kind == .question ? theme.textAccent : theme.textMuted)
            .accessibilityAddTraits(kind == .section ? .isHeader : [])
    }
}

// MARK: - Ruled card

/// The light blue ruled lines, drawn with a Canvas behind the card's lower area.
struct RuledLines: View {
    let spacing: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            for y in RuledLayout.ruleOffsets(height: size.height, spacing: spacing) {
                let line = Path(CGRect(x: 0, y: y - 1, width: size.width, height: 2))
                context.fill(line, with: .color(theme.ruleLine))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The core Index Card shape: a white card, an optional header on plain white, the
/// red line across the full width, and a ruled area below. At accessibility text
/// sizes the rules disappear (the red line stays), so big text never collides with them.
struct RuledCard<Header: View, Ruled: View>: View {
    /// Nil uses the theme's large card radius (20). Lists pass 14.
    var radius: CGFloat?
    /// Off for cards that sit inside a SpeechCard, which draws one shadow for card and tail.
    var showsShadow = true
    var minRuledHeight: CGFloat = 0
    @ViewBuilder let header: () -> Header
    @ViewBuilder let ruled: () -> Ruled

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var ruleSpacing = RuledLayout.defaultSpacing

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? theme.cardRadius)
        let shadow = theme.cardShadow
        VStack(alignment: .leading, spacing: 0) {
            // Wrapped in stacks so the padding applies to the whole header, not each line in it.
            VStack(alignment: .leading, spacing: 10) { header() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.top, 22)
                .padding(.bottom, 16)
            Rectangle()
                .fill(theme.headerRule)
                .frame(height: 3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) { ruled() }
                .frame(maxWidth: .infinity, minHeight: minRuledHeight, alignment: .topLeading)
                .padding(.horizontal, 22)
                .padding(.bottom, 18)
                .background {
                    if !typeSize.isAccessibilitySize {
                        RuledLines(spacing: ruleSpacing)
                    }
                }
        }
        .background(theme.surface)
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.surfaceBorder, lineWidth: 1))
        .shadow(color: showsShadow ? shadow.color : .clear, radius: shadow.radius, y: shadow.y)
    }
}

extension RuledCard where Header == EmptyView {
    /// A card with no header: the red line runs along the top, then the rules.
    init(radius: CGFloat? = nil, showsShadow: Bool = true, minRuledHeight: CGFloat = 0,
         @ViewBuilder ruled: @escaping () -> Ruled) {
        self.init(radius: radius, showsShadow: showsShadow, minRuledHeight: minRuledHeight,
                  header: { EmptyView() }, ruled: ruled)
    }
}

/// Answer and body text that sits on the ruled lines: 18 pt, with line spacing set so
/// each line takes exactly one rule spacing. Best effort; the rules are decorative.
struct RuledText: View {
    let text: String
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 18
    @ScaledMetric(relativeTo: .body) private var ruleSpacing = RuledLayout.defaultSpacing

    init(_ text: String) {
        self.text = text
    }

    /// The UIKit version of the font, to measure one line's height.
    private var lineHeight: CGFloat {
        let atkinson = theme.fontFamily == .atkinson ? UIFont(name: "AtkinsonHyperlegible-Regular", size: size) : nil
        return (atkinson ?? .systemFont(ofSize: size)).lineHeight
    }

    var body: some View {
        // Without rules (accessibility sizes) the text just uses comfortable spacing.
        let ruled = !typeSize.isAccessibilitySize
        Text(text)
            .font(theme.fontFamily == .atkinson ? .app(size: 18, relativeTo: .body) : .system(size: size))
            .foregroundStyle(theme.textSecondary)
            .lineSpacing(ruled ? RuledLayout.lineSpacing(ruleSpacing: ruleSpacing, lineHeight: lineHeight) : 6)
            .padding(.top, ruled ? RuledLayout.textTopPadding(ruleSpacing: ruleSpacing, lineHeight: lineHeight) : 12)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Makes a short view (like the ANSWER label) take exactly one rule row, resting on
/// its rule, so RuledText below it still lines up with the rules that follow.
private struct RuledRowModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var ruleSpacing = RuledLayout.defaultSpacing

    func body(content: Content) -> some View {
        if typeSize.isAccessibilitySize {
            content.padding(.top, 8)
        } else {
            content
                .padding(.bottom, RuledLayout.gapAboveRule + 2)
                .frame(minHeight: ruleSpacing, alignment: .bottomLeading)
        }
    }
}

// MARK: - Speech card

/// The speech-bubble tail from the app icon: a triangle hanging from the card's
/// bottom edge between about 12% and 30% of its width, pointing down and a little left.
struct SpeechTail: Shape {
    /// The full triangle, for the fill.
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.12, y: 0))
        path.addLine(to: CGPoint(x: rect.width * 0.30, y: 0))
        path.addLine(to: CGPoint(x: rect.width * 0.08, y: rect.height))
        path.closeSubpath()
        return path
    }
}

/// Only the two slanted sides of the tail, so its border joins the card's border
/// without a line across the opening.
private struct SpeechTailEdges: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.12, y: 0))
        path.addLine(to: CGPoint(x: rect.width * 0.08, y: rect.height))
        path.addLine(to: CGPoint(x: rect.width * 0.30, y: 0))
        return path
    }
}

/// A RuledCard with the icon's speech-bubble tail at the bottom left. Cold Call shows
/// the professor's spoken question in one.
struct SpeechCard<Header: View, Ruled: View>: View {
    var minRuledHeight: CGFloat = 0
    @ViewBuilder let header: () -> Header
    @ViewBuilder let ruled: () -> Ruled
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .body) private var tailHeight: CGFloat = 52

    var body: some View {
        let shadow = theme.cardShadow
        VStack(spacing: 0) {
            RuledCard(showsShadow: false, minRuledHeight: minRuledHeight, header: header, ruled: ruled)
            ZStack {
                SpeechTail().fill(theme.surface)
                SpeechTailEdges().stroke(theme.surfaceBorder, lineWidth: 1)
            }
            .frame(height: tailHeight)
            // Tuck the tail under the card's bottom border so the two read as one shape.
            .padding(.top, -2)
            .accessibilityHidden(true)
        }
        .compositingGroup()
        .shadow(color: shadow.color, radius: shadow.radius, y: shadow.y)
    }
}

// MARK: - Deck card

/// A deck on the home screen: a small white card with a red line near the top, the
/// deck name, its card count, and a due pill or a green Done check. A strip of the
/// tint color peeks out above it, so every deck looks like a little stack.
struct DeckCard: View {
    let title: String
    let cardCount: Int
    let dueCount: Int
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let radius: CGFloat = 14

    /// Side by side normally. At the largest text sizes the badge moves under the
    /// title, so a long title gets the full width instead of a narrow column.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(theme.headerRule)
                .frame(height: 3)
                .padding(.top, 12)
            layout {
                // The title takes all the room the badge doesn't need, so it only
                // wraps when it really is too long for one line.
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(theme.text(.headline, weight: .bold))
                        .foregroundStyle(theme.textPrimary)
                    Text(cardCount == 1 ? "1 card" : "\(cardCount) cards")
                        .font(theme.text(.subheadline))
                        .foregroundStyle(theme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                Group {
                    if dueCount > 0 {
                        Text("\(dueCount) due")
                            .font(theme.text(.subheadline, weight: .bold))
                            .foregroundStyle(theme.highlight.foreground)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(theme.tint, in: .capsule)
                    } else {
                        Label("Done", systemImage: "checkmark.circle.fill")
                            .font(theme.text(.subheadline, weight: .bold))
                            .foregroundStyle(theme.success)
                    }
                }
                .fixedSize()
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .background(theme.surface, in: shape)
        .overlay(shape.strokeBorder(theme.surfaceBorder, lineWidth: 1))
        .background(alignment: .top) {
            // The deck behind: a tint strip inset 10 pt, peeking 8 pt above the card.
            RoundedRectangle(cornerRadius: radius)
                .fill(theme.tint)
                .frame(height: 20)
                .padding(.horizontal, 10)
                .offset(y: -8)
                .accessibilityHidden(true)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(cardCount == 1 ? "1 card" : "\(cardCount) cards"), \(dueCount > 0 ? "\(dueCount) due" : "nothing due")")
    }
}

// MARK: - Header band

/// The brand blue band at the top of the main screens. It runs under the status bar.
private struct HeaderBandModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.textOnHeader)
            .background(theme.headerBackground.ignoresSafeArea(edges: .top))
    }
}

/// A 44 pt round button on the header band, in white at 18% opacity.
struct HeaderBandButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 44

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(theme.textOnHeader)
                .frame(width: size, height: size)
                .background(theme.textOnHeader.opacity(0.18), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Buttons

/// Primary: a full brand pill with white text. Secondary: a white pill with a brand border.
struct IndexCardPillButtonStyle: ButtonStyle {
    enum Kind {
        case primary, secondary
    }

    let kind: Kind
    let theme: Theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(theme.text(.headline, weight: .bold))
            .padding(.vertical, 13)
            .padding(.horizontal, 22)
            .frame(minHeight: 44)
            .foregroundStyle(kind == .primary ? theme.textOnHeader : theme.textAccent)
            .background {
                if kind == .primary {
                    Capsule().fill(configuration.isPressed ? theme.primaryPressed : theme.primary)
                } else {
                    Capsule()
                        .fill(configuration.isPressed ? theme.tint : theme.surface)
                        .strokeBorder(theme.textAccent, lineWidth: 1.5)
                }
            }
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// The floating Scan button on the home screen: a 64 pt brand circle with a white scan icon.
struct ScanButton: View {
    let action: () -> Void
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 64

    var body: some View {
        // Grows a little with Dynamic Type but stays a floating button, never a wall.
        let side = min(size, 80)
        Button(action: action) {
            Image(systemName: "doc.viewfinder")
                .font(.system(size: side * 0.42, weight: .semibold))
                .foregroundStyle(theme.textOnHeader)
                .frame(width: side, height: side)
                .background(theme.primary, in: .circle)
                .shadow(color: theme.primary.opacity(0.35), radius: 10, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Scan new deck")
        // Long press shows the label in large type, as toolbar buttons do.
        .accessibilityShowsLargeContentViewer {
            Label("Scan new deck", systemImage: "doc.viewfinder")
        }
    }
}

/// A rating button's label: 15 pt bold over the 12 pt interval, as in the spec.
/// The button itself uses `.ratingButton(_:)`, which gives the 64 pt tile in the rating's colors.
struct IndexCardRatingLabel: View {
    let rating: Rating
    let interval: String
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 2) {
            Text(rating.label)
                .font(theme.text(.subheadline, weight: .bold))
            Text(interval)
                .font(theme.text(.caption))
        }
    }
}

extension View {
    /// Takes one rule row inside a RuledCard's ruled area.
    func ruledRow() -> some View {
        modifier(RuledRowModifier())
    }

    /// The brand header band behind a screen's title area.
    func indexCardHeaderBand() -> some View {
        modifier(HeaderBandModifier())
    }
}

// MARK: - Previews

#if DEBUG
/// Every Index Card component on one screen, for checking light and dark at a glance.
private struct IndexCardGallery: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text("Today")
                        .font(.system(.title, weight: .heavy))
                    Spacer()
                    HeaderBandButton(systemImage: "person.crop.circle", label: "Account") {}
                }
                .padding()
                .indexCardHeaderBand()

                Group {
                    RuledCard {
                        IndexCardLabel("QUESTION", kind: .question)
                        Text("What does duration measure for a bond?")
                            .font(.system(.title2, weight: .bold))
                            .tracking(-0.3)
                            .foregroundStyle(theme.textPrimary)
                    } ruled: {
                        VStack(alignment: .leading, spacing: 0) {
                            IndexCardLabel("ANSWER", kind: .answer)
                                .ruledRow()
                            RuledText("How sensitive the bond's price is to a change in interest rates, measured in years.")
                        }
                    }

                    SpeechCard {
                        IndexCardLabel("PROFESSOR ASKS", kind: .question)
                        Text("Walk me through what the economic order quantity balances.")
                            .font(.system(.title3, weight: .bold))
                            .foregroundStyle(theme.textPrimary)
                    } ruled: {
                        Color.clear.frame(height: 40)
                    }

                    IndexCardLabel("YOUR DECKS")
                    DeckCard(title: "Corporate Finance", cardCount: 24, dueCount: 6)
                    DeckCard(title: "Marketing Strategy", cardCount: 1, dueCount: 0)

                    HStack {
                        Button("Start review") {}
                            .buttonStyle(IndexCardPillButtonStyle(kind: .primary, theme: theme))
                        Button("Cold call me") {}
                            .buttonStyle(IndexCardPillButtonStyle(kind: .secondary, theme: theme))
                    }

                    HStack(spacing: 8) {
                        ForEach(Rating.allCases) { rating in
                            Button {} label: {
                                IndexCardRatingLabel(rating: rating, interval: rating == .again ? "10 min" : "3 days")
                            }
                            .ratingButton(rating)
                        }
                    }

                    HStack {
                        Spacer()
                        ScanButton {}
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
        .background(theme.background)
    }
}

#Preview("Index Card light") {
    IndexCardGallery()
        .environment(\.theme, .indexCard)
        .preferredColorScheme(.light)
}

#Preview("Index Card dark") {
    IndexCardGallery()
        .environment(\.theme, .indexCardNight)
        .preferredColorScheme(.dark)
}
#endif

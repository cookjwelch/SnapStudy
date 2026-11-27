import SwiftUI

// Small reusable pieces so screens don't repeat styling. Each one draws today's
// look under Classic and the Heights look otherwise, reading only from the theme.

/// The card behind a flashcard, a deck row or a stat tile.
struct ThemedCard: ViewModifier {
    /// The gold bar along the top edge, as on the review card.
    var showsTopBar = false
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius)
        let shadow = theme.cardShadow
        if theme.isClassic {
            content.background(
                shape
                    .fill(theme.surface)
                    .shadow(color: shadow.color, radius: shadow.radius, y: shadow.y)
            )
        } else {
            content.background(
                ZStack(alignment: .top) {
                    shape.fill(theme.surface)
                    if showsTopBar {
                        Rectangle()
                            .fill(theme.accent)
                            .frame(height: 6)
                    }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(theme.surfaceBorder, lineWidth: 1))
                .shadow(color: shadow.color, radius: shadow.radius, y: shadow.y)
            )
        }
    }
}

/// The maroon band at the top of the main screens. Classic has no band.
struct ThemedHeader: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content
        } else {
            content
                .foregroundStyle(theme.textOnHeader)
                .background(theme.headerBackground.ignoresSafeArea(edges: .top))
        }
    }
}

/// The small caps labels like QUESTION and ANSWER.
struct ThemedSectionLabel: View {
    let text: String
    @Environment(\.theme) private var theme

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        if theme.isClassic {
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        } else {
            // 12 pt bold with about 0.14 em of letter spacing.
            Text(text)
                .font(theme.body(.caption).bold())
                .tracking(1.7)
                .foregroundStyle(theme.textAccent)
        }
    }
}

/// A Heights rating button: a solid rounded tile in the rating's colors.
struct RatingButtonStyle: ButtonStyle {
    let colors: RatingColors
    let radius: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 64)
            .foregroundStyle(colors.foreground)
            .background(colors.background, in: .rect(cornerRadius: radius))
            .opacity(configuration.isPressed ? 0.8 : (isEnabled ? 1 : 0.5))
    }
}

/// A Heights main action: solid maroon with white text, darker while pressed.
struct ThemedPrimaryButtonStyle: ButtonStyle {
    let theme: Theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(theme.body(.headline))
            .padding(.vertical, 14)
            .padding(.horizontal, 20)
            .foregroundStyle(theme.textOnHeader)
            .background(configuration.isPressed ? theme.primaryPressed : theme.primary,
                        in: .rect(cornerRadius: theme.buttonRadius))
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// Picks the system style under Classic and the themed style under Heights,
/// so a screen writes `.ratingButton(.good)` once and gets the right look.
private struct RatingButtonModifier: ViewModifier {
    let rating: Rating
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let colors = theme.colors(for: rating)
        if theme.isClassic {
            content
                .buttonStyle(.bordered)
                .tint(colors.background)
        } else {
            content.buttonStyle(RatingButtonStyle(colors: colors, radius: theme.buttonRadius))
        }
    }
}

private struct PrimaryButtonModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(ThemedPrimaryButtonStyle(theme: theme))
        }
    }
}

extension View {
    func themedCard(showsTopBar: Bool = false) -> some View {
        modifier(ThemedCard(showsTopBar: showsTopBar))
    }

    func themedHeader() -> some View {
        modifier(ThemedHeader())
    }

    func ratingButton(_ rating: Rating) -> some View {
        modifier(RatingButtonModifier(rating: rating))
    }

    func themedPrimaryButton() -> some View {
        modifier(PrimaryButtonModifier())
    }
}

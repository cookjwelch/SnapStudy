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
                .font(theme.text(.caption, weight: .semibold))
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
    let colors: ColorPair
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

/// A Heights secondary action: outlined in the brand color on the card surface.
struct ThemedSecondaryButtonStyle: ButtonStyle {
    let theme: Theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.buttonRadius)
        configuration.label
            .font(theme.body(.headline))
            .padding(.vertical, 14)
            .padding(.horizontal, 20)
            .foregroundStyle(theme.textAccent)
            .background(shape.fill(configuration.isPressed ? theme.surfaceBorder : theme.surface))
            .overlay(shape.strokeBorder(theme.primary, lineWidth: 1.5))
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// A Heights highlight action: light gold with maroon text, like Start Review on the home band.
struct ThemedGoldButtonStyle: ButtonStyle {
    let theme: Theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(theme.body(.headline))
            .padding(.vertical, 14)
            .padding(.horizontal, 20)
            .foregroundStyle(theme.highlight.foreground)
            .background(theme.highlight.background, in: .rect(cornerRadius: theme.buttonRadius))
            .opacity(configuration.isPressed ? 0.8 : (isEnabled ? 1 : 0.5))
    }
}

/// Which list row background to use in Heights.
enum ThemedRowStyle {
    case card       // a white card on the ivory page
    case clear      // no background, for rows that draw their own cards
    case plain      // a white row on the ivory page, for Forms with normal grouped rows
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
                .font(.app(.body))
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
            content.buttonStyle(.borderedProminent).font(.app(.body))
        } else if theme.isIndexCard {
            content.buttonStyle(IndexCardPillButtonStyle(kind: .primary, theme: theme))
        } else {
            content.buttonStyle(ThemedPrimaryButtonStyle(theme: theme))
        }
    }
}

private struct SecondaryButtonModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content.buttonStyle(.bordered).font(.app(.body))
        } else if theme.isIndexCard {
            content.buttonStyle(IndexCardPillButtonStyle(kind: .secondary, theme: theme))
        } else {
            content.buttonStyle(ThemedSecondaryButtonStyle(theme: theme))
        }
    }
}

/// Classic passes in the exact tint it used before (for example green on Make Flashcards).
private struct GoldButtonModifier: ViewModifier {
    let classicTint: Color?
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content
                .buttonStyle(.borderedProminent)
                .tint(classicTint)
        } else {
            content.buttonStyle(ThemedGoldButtonStyle(theme: theme))
        }
    }
}

/// Heights: an ivory page behind a List or Form instead of the system grey.
private struct ListBackgroundModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            // Lists and forms set their own text fonts, so Atkinson is set here too.
            content.font(.app(.body))
        } else {
            content
                .scrollContentBackground(.hidden)
                .background(theme.background)
        }
    }
}

private struct RowBackgroundModifier: ViewModifier {
    let style: ThemedRowStyle
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content
        } else {
            switch style {
            case .card where theme.isIndexCard:
                // A small index card: white, 14 pt corners, a thin border and the red line on top.
                content.listRowBackground(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(theme.surface)
                        .overlay(alignment: .top) {
                            Rectangle().fill(theme.headerRule).frame(height: 3)
                        }
                        .clipShape(.rect(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(theme.surfaceBorder, lineWidth: 1))
                        .padding(.vertical, 4)
                )
                .listRowSeparator(.hidden)
            case .card:
                content.listRowBackground(
                    RoundedRectangle(cornerRadius: theme.cardRadius)
                        .fill(theme.surface)
                        .strokeBorder(theme.surfaceBorder, lineWidth: 1)
                        .padding(.vertical, 4)
                )
                .listRowSeparator(.hidden)
            case .clear:
                content
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            case .plain:
                content.listRowBackground(theme.surface)
            }
        }
    }
}

/// Heights: a text field on white with a thin warm border. Classic keeps the rounded border style.
private struct FieldModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content.textFieldStyle(.roundedBorder)
        } else {
            content
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .foregroundStyle(theme.textPrimary)
                .background(theme.surface, in: .rect(cornerRadius: theme.buttonRadius))
                .overlay(RoundedRectangle(cornerRadius: theme.buttonRadius).strokeBorder(theme.surfaceBorder, lineWidth: 1))
        }
    }
}

/// A page thumbnail. Classic keeps its small radius and grey border; Heights uses
/// the card radius and a thin gold border.
private struct PageThumbnailModifier: ViewModifier {
    let classicRadius: CGFloat
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let radius = theme.isClassic ? classicRadius : theme.isIndexCard ? 14 : theme.cardRadius
        content
            .clipShape(RoundedRectangle(cornerRadius: radius))
            // A thin border so white pages stand out from the white background.
            .overlay {
                if theme.isClassic {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(.secondary.opacity(0.4), lineWidth: 1)
                } else if theme.isIndexCard {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(theme.surfaceBorder, lineWidth: 1)
                } else {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(theme.accent, lineWidth: 1)
                }
            }
    }
}

/// Heights: the ivory page behind a whole screen. Classic leaves the screen alone.
private struct PageModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content
        } else {
            // Fill the whole screen first, so a narrow screen like a loading spinner
            // still gets the ivory page edge to edge.
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.background.ignoresSafeArea())
        }
    }
}

/// Heights: a maroon navigation bar with white text, like the review header band.
private struct NavBarModifier: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if theme.isClassic {
            content
        } else {
            content
                .toolbarBackground(theme.headerBackground, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

extension View {
    func themedNavigationBar() -> some View {
        modifier(NavBarModifier())
    }

    func themedPage() -> some View {
        modifier(PageModifier())
    }

    func pageThumbnail(classicRadius: CGFloat) -> some View {
        modifier(PageThumbnailModifier(classicRadius: classicRadius))
    }

    func themedSecondaryButton() -> some View {
        modifier(SecondaryButtonModifier())
    }

    func themedGoldButton(classicTint: Color? = nil) -> some View {
        modifier(GoldButtonModifier(classicTint: classicTint))
    }

    func themedListBackground() -> some View {
        modifier(ListBackgroundModifier())
    }

    func themedRow(_ style: ThemedRowStyle = .card) -> some View {
        modifier(RowBackgroundModifier(style: style))
    }

    func themedField() -> some View {
        modifier(FieldModifier())
    }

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

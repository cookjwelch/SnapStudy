import SwiftUI

/// Every color, shape and font a screen needs, so views never hard-code a look.
/// RootView picks one (Classic or Heights) and puts it in the environment;
/// views read it with `@Environment(\.theme)`.
struct Theme: Equatable {
    let variant: ThemeVariant

    // Surfaces
    let background: Color
    let surface: Color          // cards, sheets, list rows
    let surfaceBorder: Color
    let headerBackground: Color // top band on main screens

    // Brand
    let primary: Color          // main actions
    let primaryPressed: Color
    let accent: Color           // decorative gold: rules, bars, highlights
    let accentOnPrimary: Color  // gold that reads on the header

    // Text
    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color
    let textOnHeader: Color
    let textAccent: Color       // labels and links in the brand color

    // Ratings
    let again: RatingColors
    let hard: RatingColors
    let good: RatingColors
    let easy: RatingColors

    // Mastery (concept map, stats, deck detail)
    let masteryWeak: Color
    let masteryMid: Color
    let masteryStrong: Color
    let masteryNew: Color

    // Shape and type
    let cardRadius: CGFloat
    let buttonRadius: CGFloat
    let cardShadow: ThemeShadow
    let fontFamily: ThemeFontFamily

    var isClassic: Bool { variant == .classic }

    func colors(for rating: Rating) -> RatingColors {
        switch rating {
        case .again: again
        case .hard: hard
        case .good: good
        case .easy: easy
        }
    }

    /// The serif used for screen titles, deck names, questions and big numbers.
    /// It scales with Dynamic Type relative to `style`. Classic uses the system font.
    func display(_ size: CGFloat, relativeTo style: Font.TextStyle, weight: DisplayWeight = .semibold) -> Font {
        switch fontFamily {
        case .system:
            return .system(style)
        case .playfair:
            if ThemeFontFamily.isPlayfairInstalled {
                return .custom(weight.playfairName, size: size, relativeTo: style)
            }
            // Until the Playfair files are added, Apple's built-in serif stands in.
            let serif = Font.system(style, design: .serif, weight: weight == .bold ? .bold : .semibold)
            return weight == .italic ? serif.weight(.regular).italic() : serif
        }
    }

    /// Everything that isn't display text: answers, buttons, labels and lists.
    func body(_ style: Font.TextStyle) -> Font {
        .system(style)
    }
}

/// A rating button's fill and the text drawn on it.
struct RatingColors: Equatable {
    let background: Color
    let foreground: Color
}

struct ThemeShadow: Equatable {
    let color: Color
    let radius: CGFloat
    let y: CGFloat
}

enum ThemeFontFamily: Equatable {
    case system
    case playfair

    /// The font files are added by hand (see HEIGHTS_THEME.md Part 6), so check first.
    static let isPlayfairInstalled = UIFont(name: DisplayWeight.semibold.playfairName, size: 12) != nil
}

enum DisplayWeight: Equatable {
    case semibold
    case bold
    case italic

    /// The PostScript names inside the Playfair Display font files.
    var playfairName: String {
        switch self {
        case .semibold: "PlayfairDisplay-SemiBold"
        case .bold: "PlayfairDisplay-Bold"
        case .italic: "PlayfairDisplay-Italic"
        }
    }
}

extension Theme {
    /// Today's look, value for value, so switching back to Classic changes nothing.
    static let classic = Theme(
        variant: .classic,
        background: Color(.systemGroupedBackground),
        surface: Color(.secondarySystemBackground),
        surfaceBorder: .clear,
        headerBackground: .clear,
        primary: .accentColor,
        primaryPressed: .accentColor,
        accent: .accentColor,
        accentOnPrimary: .white,
        textPrimary: .primary,
        textSecondary: .secondary,
        textMuted: .secondary,
        textOnHeader: .primary,
        textAccent: .accentColor,
        again: RatingColors(background: .red, foreground: .red),
        hard: RatingColors(background: .orange, foreground: .orange),
        good: RatingColors(background: .green, foreground: .green),
        easy: RatingColors(background: .blue, foreground: .blue),
        masteryWeak: .red,
        masteryMid: .orange,
        masteryStrong: .green,
        masteryNew: Color(.systemGray3),
        cardRadius: 24,
        buttonRadius: 12,
        cardShadow: ThemeShadow(color: .black.opacity(0.08), radius: 12, y: 6),
        fontFamily: .system)

    static let heights = Theme(variant: .heightsLight, palette: .light)
    static let heightsNight = Theme(variant: .heightsNight, palette: .night)

    /// The theme for the stored Appearance choice and the current light or dark mode.
    static func resolve(_ choice: ThemeChoice, colorScheme: ColorScheme) -> Theme {
        switch choice.variant(isDark: colorScheme == .dark) {
        case .classic: .classic
        case .heightsLight: .heights
        case .heightsNight: .heightsNight
        }
    }

    private init(variant: ThemeVariant, palette: HeightsPalette) {
        self.init(
            variant: variant,
            background: Color(hex: palette.background),
            surface: Color(hex: palette.surface),
            surfaceBorder: Color(hex: palette.surfaceBorder),
            headerBackground: Color(hex: palette.headerBackground),
            primary: Color(hex: palette.primary),
            primaryPressed: Color(hex: palette.primaryPressed),
            accent: Color(hex: palette.accent),
            accentOnPrimary: Color(hex: palette.accentOnPrimary),
            textPrimary: Color(hex: palette.textPrimary),
            textSecondary: Color(hex: palette.textSecondary),
            textMuted: Color(hex: palette.textMuted),
            textOnHeader: Color(hex: palette.textOnHeader),
            textAccent: Color(hex: palette.textAccent),
            again: RatingColors(palette.again),
            hard: RatingColors(palette.hard),
            good: RatingColors(palette.good),
            easy: RatingColors(palette.easy),
            masteryWeak: Color(hex: palette.masteryWeak),
            masteryMid: Color(hex: palette.masteryMid),
            masteryStrong: Color(hex: palette.masteryStrong),
            masteryNew: Color(hex: palette.masteryNew),
            cardRadius: 18,
            buttonRadius: 14,
            // The mockup's "0 10 30" shadow in warm brown at 10%. SwiftUI's radius is half the CSS blur.
            cardShadow: ThemeShadow(color: Color(hex: 0x4A2814).opacity(0.10), radius: 15, y: 10),
            fontFamily: .playfair)
    }
}

private extension RatingColors {
    init(_ pair: HeightsPalette.Pair) {
        self.init(background: Color(hex: pair.background), foreground: Color(hex: pair.foreground))
    }
}

private extension Color {
    /// A color from a hex number like 0x8A100B. Only the theme uses hex values.
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension EnvironmentValues {
    /// The current theme. Classic unless RootView injects another one.
    @Entry var theme: Theme = .classic
}

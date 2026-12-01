import SwiftUI

/// Every color, shape and font a screen needs, so views never hard-code a look.
/// RootView picks one (Index Card, Classic or Heights) and puts it in the environment;
/// views read it with `@Environment(\.theme)`.
struct Theme: Equatable {
    let variant: ThemeVariant

    // Surfaces
    let background: Color
    let surface: Color          // cards, sheets, list rows
    let surfaceBorder: Color
    let headerBackground: Color // top band on main screens

    // Brand
    var primary: Color          // main actions
    var primaryPressed: Color
    var accent: Color           // decorative gold: rules, bars, highlights
    let accentOnPrimary: Color  // gold that reads on the header

    // Text
    var textPrimary: Color
    var textSecondary: Color
    var textMuted: Color
    var textOnHeader: Color
    let textAccent: Color       // labels and links in the brand color
    let error: Color            // error messages
    var dueText: Color          // "Due now" on a card row

    /// Light gold with maroon text: due pills and the gold buttons.
    let highlight: ColorPair

    // Ratings
    let again: ColorPair
    let hard: ColorPair
    let good: ColorPair
    let easy: ColorPair

    // Index card details. Classic and Heights don't draw these, so their values only
    // need to be sensible.
    let headerRule: Color       // the red line across a card
    let ruleLine: Color         // light blue ruled lines (decorative)
    let tint: Color             // due pills, the deck peeking out behind, secondary fills
    let answerLabel: Color      // the ANSWER label
    let success: Color          // the Done checkmark

    // Mastery (concept map, stats, deck detail)
    let masteryWeak: Color
    let masteryMid: Color
    let masteryStrong: Color
    let masteryNew: Color

    // Shape and type
    let cardRadius: CGFloat
    let buttonRadius: CGFloat
    let cardShadow: ThemeShadow
    /// A var so Index Card can switch to Atkinson Hyperlegible from Settings.
    var fontFamily: ThemeFontFamily

    var isClassic: Bool { variant == .classic }
    var isIndexCard: Bool { variant == .indexCardLight || variant == .indexCardNight }
    var isHeights: Bool { variant == .heightsLight || variant == .heightsNight }

    /// Lines, links and small highlights that aren't text: gold in Heights, the accent
    /// in Classic, brand blue in Index Card (whose `accent` is the red card line).
    var decoration: Color { isIndexCard ? textAccent : accent }

    /// Chart grid lines: faint gold in Heights, the light blue rules in Index Card.
    var gridLine: Color { isIndexCard ? ruleLine : accent.opacity(0.3) }

    /// For screens drawn on the brand blue itself, like Index Card's Cold Call: text and
    /// decorations turn white, and main buttons become white pills with blue text.
    /// Cards placed on that screen keep using the normal theme.
    func onBrand() -> Theme {
        var theme = self
        let white = textOnHeader
        theme.textPrimary = white
        theme.textSecondary = white
        // 95%, because 90% white on the brand blue is 4.49:1, just under the 4.5:1 minimum.
        theme.textMuted = white.opacity(0.95)
        theme.dueText = white
        theme.accent = white
        theme.primary = white
        theme.primaryPressed = white.opacity(0.85)
        // The bright button blue reads on the white pill in both light and dark mode.
        theme.textOnHeader = primary
        return theme
    }

    /// The color for a card stage on the deck detail tiles.
    func color(for stage: Card.Stage) -> Color {
        switch stage {
        case .new: masteryNew
        case .learning: masteryMid
        case .mastered: masteryStrong
        }
    }

    func colors(for rating: Rating) -> ColorPair {
        switch rating {
        case .again: again
        case .hard: hard
        case .good: good
        case .easy: easy
        }
    }

    /// The font for screen titles, deck names, questions and big numbers. It scales with
    /// Dynamic Type relative to `style`. Heights uses a serif, Index Card SF Pro in bold.
    /// `classic` is the font Classic used in that spot, when it wasn't the plain text style.
    func display(_ size: CGFloat, relativeTo style: Font.TextStyle, weight: DisplayWeight = .semibold,
                 classic: Font? = nil) -> Font {
        switch fontFamily {
        case .atkinson:
            if isClassic { return classic ?? .app(style) }
            return .app(size: size, relativeTo: style, bold: weight != .italic)
        case .system:
            let scaled = UIFontMetrics(forTextStyle: style.uiTextStyle).scaledValue(for: size)
            if weight == .italic { return .system(size: scaled).italic() }
            return .system(size: scaled, weight: .bold)
        case .playfair:
            if ThemeFontFamily.isPlayfairInstalled {
                return .custom(weight.playfairName, size: size, relativeTo: style)
            }
            // Until the Playfair files are added, Apple's built-in serif stands in at the
            // same size, scaled for the current Dynamic Type setting.
            let scaled = UIFontMetrics(forTextStyle: style.uiTextStyle).scaledValue(for: size)
            let serif = Font.system(size: scaled, weight: weight == .bold ? .bold : .semibold, design: .serif)
            return weight == .italic ? serif.weight(.regular).italic() : serif
        }
    }

    /// Everything that isn't display text: answers, buttons, labels and lists.
    func body(_ style: Font.TextStyle) -> Font {
        text(style)
    }

    /// The text font for a style. Classic uses Atkinson Hyperlegible, and so does Index
    /// Card when it's switched on in Settings. Otherwise it's the system font (SF Pro).
    func text(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        if fontFamily == .atkinson { return .app(style, weight: weight ?? .regular) }
        let base = Font.system(style)
        return weight.map { base.weight($0) } ?? base
    }
}

/// A fill and the text drawn on it, like a rating button or a due pill.
struct ColorPair: Equatable {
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
    case atkinson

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
        error: .red,
        dueText: .orange,
        highlight: ColorPair(background: .orange.opacity(0.2), foreground: .orange),
        again: ColorPair(background: .red, foreground: .red),
        hard: ColorPair(background: .orange, foreground: .orange),
        good: ColorPair(background: .green, foreground: .green),
        easy: ColorPair(background: .blue, foreground: .blue),
        headerRule: .red,
        ruleLine: Color(.separator),
        tint: Color(.tertiarySystemFill),
        answerLabel: .secondary,
        success: .green,
        masteryWeak: .red,
        masteryMid: .orange,
        masteryStrong: .green,
        masteryNew: Color(.systemGray3),
        cardRadius: 24,
        buttonRadius: 12,
        cardShadow: ThemeShadow(color: .black.opacity(0.08), radius: 12, y: 6),
        fontFamily: .atkinson)

    static let heights = Theme(variant: .heightsLight, palette: HeightsPalette.light)
    static let heightsNight = Theme(variant: .heightsNight, palette: HeightsPalette.night)
    static let indexCard = Theme(variant: .indexCardLight, palette: IndexCardPalette.light)
    static let indexCardNight = Theme(variant: .indexCardNight, palette: IndexCardPalette.night)

    /// The theme for the stored Appearance choice and the current light or dark mode.
    /// `hyperlegible` switches Index Card's text to Atkinson Hyperlegible.
    static func resolve(_ choice: ThemeChoice, colorScheme: ColorScheme, hyperlegible: Bool = false) -> Theme {
        switch choice.variant(isDark: colorScheme == .dark) {
        case .classic: return .classic
        case .heightsLight: return .heights
        case .heightsNight: return .heightsNight
        case .indexCardLight, .indexCardNight:
            var theme = colorScheme == .dark ? Theme.indexCardNight : .indexCard
            if hyperlegible { theme.fontFamily = ThemeFontFamily.atkinson }
            return theme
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
            error: Color(hex: palette.textAccent),
            dueText: Color(hex: palette.textAccent),
            highlight: ColorPair(palette.highlight),
            again: ColorPair(palette.again),
            hard: ColorPair(palette.hard),
            good: ColorPair(palette.good),
            easy: ColorPair(palette.easy),
            headerRule: Color(hex: palette.accent),
            ruleLine: Color(hex: palette.surfaceBorder),
            tint: Color(hex: palette.highlight.background),
            answerLabel: Color(hex: palette.textAccent),
            success: Color(hex: palette.masteryStrong),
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

    private init(variant: ThemeVariant, palette: IndexCardPalette) {
        self.init(
            variant: variant,
            background: Color(hex: palette.background),
            surface: Color(hex: palette.surface),
            surfaceBorder: Color(hex: palette.surfaceBorder),
            headerBackground: Color(hex: palette.headerBand),
            primary: Color(hex: palette.button),
            primaryPressed: Color(hex: palette.buttonPressed),
            // Components draw their decorative top bar in `accent`, which here is the red line.
            accent: Color(hex: palette.headerRule),
            accentOnPrimary: Color(hex: palette.textOnBrand),
            textPrimary: Color(hex: palette.textPrimary),
            textSecondary: Color(hex: palette.textSecondary),
            textMuted: Color(hex: palette.textMuted),
            textOnHeader: Color(hex: palette.textOnBrand),
            textAccent: Color(hex: palette.brand),
            error: Color(hex: palette.answerLabel),
            dueText: Color(hex: palette.brand),
            highlight: ColorPair(background: Color(hex: palette.tint), foreground: Color(hex: palette.onTint)),
            again: ColorPair(palette.again),
            hard: ColorPair(palette.hard),
            good: ColorPair(palette.good),
            easy: ColorPair(palette.easy),
            headerRule: Color(hex: palette.headerRule),
            ruleLine: Color(hex: palette.ruleLine),
            tint: Color(hex: palette.tint),
            answerLabel: Color(hex: palette.answerLabel),
            success: Color(hex: palette.success),
            masteryWeak: Color(hex: palette.masteryWeak),
            masteryMid: Color(hex: palette.masteryMid),
            masteryStrong: Color(hex: palette.masteryStrong),
            masteryNew: Color(hex: palette.masteryNew),
            cardRadius: 20,
            buttonRadius: 14,
            // Navy at 10%, radius about 14, y about 8, as in the spec.
            cardShadow: ThemeShadow(color: Color(hex: 0x14213D).opacity(0.10), radius: 14, y: 8),
            fontFamily: .system)
    }
}

private extension ColorPair {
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

private extension Font.TextStyle {
    /// The matching UIKit text style, for scaling the stand-in serif.
    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

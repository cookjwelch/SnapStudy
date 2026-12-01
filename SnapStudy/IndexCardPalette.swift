import Foundation

/// The Index Card colors as plain hex numbers, matching the app icon: a white index
/// card with a red header line and light blue rules on bright blue. Kept free of
/// SwiftUI so the contrast check runs in unit tests. Theme.swift turns these into colors.
nonisolated struct IndexCardPalette: Equatable {
    typealias Pair = HeightsPalette.Pair

    /// Header band, labels and accents.
    let brand: UInt32
    /// The header band behind the title. Same as brand in light mode, deep navy at night.
    let headerBand: UInt32
    /// Primary buttons, with white text.
    let button: UInt32
    let buttonPressed: UInt32
    let background: UInt32
    let surface: UInt32
    let surfaceBorder: UInt32
    /// The red line across every card.
    let headerRule: UInt32
    /// The light blue ruled lines. Decorative, so exempt from the contrast check.
    let ruleLine: UInt32
    /// Due pills, the "deck behind" peek and secondary fills.
    let tint: UInt32
    /// Text on a tint pill.
    let onTint: UInt32
    let textPrimary: UInt32
    let textSecondary: UInt32
    let textMuted: UInt32
    let textOnBrand: UInt32
    /// The ANSWER label and error text, in red ink. The spec's D63A3F was 4.28:1 on the
    /// pale blue page, so light mode uses the slightly darker CE383D (4.57:1).
    let answerLabel: UInt32
    /// The Done checkmark.
    let success: UInt32
    let again: Pair
    let hard: Pair
    let good: Pair
    let easy: Pair
    let masteryWeak: UInt32
    let masteryMid: UInt32
    let masteryStrong: UInt32
    let masteryNew: UInt32

    static let light = IndexCardPalette(
        brand: 0x2F5BFF, headerBand: 0x2F5BFF, button: 0x2F5BFF, buttonPressed: 0x1E3FCC,
        background: 0xF3F6FF, surface: 0xFFFFFF, surfaceBorder: 0xD9E2FF,
        headerRule: 0xF0565A, ruleLine: 0xDCE5FF, tint: 0xE3EAFF, onTint: 0x1E3FCC,
        textPrimary: 0x14213D, textSecondary: 0x3A4766, textMuted: 0x5B6785, textOnBrand: 0xFFFFFF,
        answerLabel: 0xCE383D, success: 0x1B7F45,
        again: Pair(background: 0xD63A3F, foreground: 0xFFFFFF),
        hard: Pair(background: 0xFFE9B8, foreground: 0x6B4A00),
        good: Pair(background: 0x1B7F45, foreground: 0xFFFFFF),
        easy: Pair(background: 0xDCE6FF, foreground: 0x1E3FCC),
        masteryWeak: 0xD63A3F, masteryMid: 0xE5A100, masteryStrong: 0x1B7F45, masteryNew: 0xB8C2DC)

    /// Index Card at night. The spec gives no night values for the buttons, pill text,
    /// Done check or mastery colors, so: buttons stay the light brand blue (the night
    /// brand is too pale for white text), pill text uses the night easy color, the Done
    /// check is a lighter green that reads on navy, and mastery matches light.
    static let night = IndexCardPalette(
        brand: 0x8FA6FF, headerBand: 0x16246B, button: 0x2F5BFF, buttonPressed: 0x1E3FCC,
        background: 0x0C1230, surface: 0x18204A, surfaceBorder: 0x2A3670,
        headerRule: 0xFF6B6F, ruleLine: 0x26305F, tint: 0x23306B, onTint: 0xB9C8FF,
        textPrimary: 0xEEF2FF, textSecondary: 0xC4CCE8, textMuted: 0x9AA4C8, textOnBrand: 0xFFFFFF,
        answerLabel: 0xFF8A8D, success: 0x4CC27E,
        again: Pair(background: 0xD63A3F, foreground: 0xFFFFFF),
        hard: Pair(background: 0x4A3A14, foreground: 0xFFD98A),
        good: Pair(background: 0x1B7F45, foreground: 0xFFFFFF),
        easy: Pair(background: 0x23306B, foreground: 0xB9C8FF),
        masteryWeak: 0xD63A3F, masteryMid: 0xE5A100, masteryStrong: 0x1B7F45, masteryNew: 0xB8C2DC)

    /// Every place text sits on a color, for the 4.5:1 contrast check.
    var textPairs: [(name: String, foreground: UInt32, background: UInt32)] {
        var pairs: [(name: String, foreground: UInt32, background: UInt32)] = []
        for (name, text) in [("textPrimary", textPrimary), ("textSecondary", textSecondary), ("textMuted", textMuted),
                             ("brand", brand), ("answerLabel", answerLabel), ("success", success)] {
            pairs.append(("\(name) on background", text, background))
            pairs.append(("\(name) on surface", text, surface))
        }
        pairs.append(("textOnBrand on header band", textOnBrand, headerBand))
        pairs.append(("textOnBrand on button", textOnBrand, button))
        pairs.append(("textOnBrand on pressed button", textOnBrand, buttonPressed))
        pairs.append(("onTint on tint pill", onTint, tint))
        for (name, pair) in [("again", again), ("hard", hard), ("good", good), ("easy", easy)] {
            pairs.append(("\(name) button", pair.foreground, pair.background))
        }
        return pairs
    }

    /// The same colors in the shape the widget already draws with, so the widget reuses
    /// its tested layout: a blue small widget with a white count, and pale blue medium
    /// and large widgets with the red card line along the top.
    var widgetPalette: HeightsPalette {
        HeightsPalette(
            background: background, surface: surface, surfaceBorder: surfaceBorder,
            headerBackground: headerBand, primary: button, primaryPressed: buttonPressed,
            accent: headerRule, accentOnPrimary: textOnBrand,
            textPrimary: textPrimary, textSecondary: textSecondary, textMuted: textMuted, textOnHeader: textOnBrand,
            again: again, hard: hard, good: good, easy: easy,
            highlight: Pair(background: tint, foreground: onTint),
            masteryWeak: masteryWeak, masteryMid: masteryMid, masteryStrong: masteryStrong, masteryNew: masteryNew,
            textAccent: brand)
    }
}

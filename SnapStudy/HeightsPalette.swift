import Foundation

/// The Heights colors as plain hex numbers. Kept free of SwiftUI so the contrast
/// check runs in unit tests. Theme.swift turns these into SwiftUI colors.
nonisolated struct HeightsPalette: Equatable {
    /// A rating button: its fill and the text drawn on it.
    struct Pair: Equatable {
        let background: UInt32
        let foreground: UInt32
    }

    let background: UInt32
    let surface: UInt32
    let surfaceBorder: UInt32
    let headerBackground: UInt32
    let primary: UInt32
    let primaryPressed: UInt32
    let accent: UInt32
    let accentOnPrimary: UInt32
    let textPrimary: UInt32
    let textSecondary: UInt32
    let textMuted: UInt32
    let textOnHeader: UInt32
    let again: Pair
    let hard: Pair
    let good: Pair
    let easy: Pair
    /// Light gold with maroon text, for due pills and gold buttons.
    let highlight: Pair
    let masteryWeak: UInt32
    let masteryMid: UInt32
    let masteryStrong: UInt32
    let masteryNew: UInt32
    /// The color for text that would be maroon (links, section labels). Maroon on
    /// light, gold at night, because the night red is too dark to read as text.
    let textAccent: UInt32

    static let light = HeightsPalette(
        background: 0xFAF6EF, surface: 0xFFFFFF, surfaceBorder: 0xE6DCC8,
        headerBackground: 0x8A100B, primary: 0x8A100B, primaryPressed: 0x5E0B07,
        accent: 0xB29D6C, accentOnPrimary: 0xD9C59A,
        textPrimary: 0x2A1A17, textSecondary: 0x4A3B36, textMuted: 0x6B5A45, textOnHeader: 0xFFFFFF,
        again: Pair(background: 0x8A100B, foreground: 0xFFFFFF),
        hard: Pair(background: 0xF1E6D3, foreground: 0x5A3A12),
        good: Pair(background: 0x2F5D3A, foreground: 0xFFFFFF),
        easy: Pair(background: 0xB29D6C, foreground: 0x2A1A17),
        highlight: Pair(background: 0xD9C59A, foreground: 0x8A100B),
        masteryWeak: 0x8A100B, masteryMid: 0xC9A85F, masteryStrong: 0x3E7A4C, masteryNew: 0xBDB3A3,
        textAccent: 0x8A100B)

    /// Heights at night. The spec gives no night mastery colors, so they match light.
    static let night = HeightsPalette(
        background: 0x160B0A, surface: 0x24130F, surfaceBorder: 0x3D2621,
        headerBackground: 0x6E0E0A, primary: 0xC23A2F, primaryPressed: 0x9E2A21,
        accent: 0xD9C59A, accentOnPrimary: 0xE6D3A8,
        textPrimary: 0xF5EEE6, textSecondary: 0xD8CBBE, textMuted: 0xB3A291, textOnHeader: 0xFFFFFF,
        again: Pair(background: 0x8A100B, foreground: 0xFFFFFF),
        hard: Pair(background: 0x3A2A1A, foreground: 0xEBD9B8),
        good: Pair(background: 0x2F5D3A, foreground: 0xFFFFFF),
        easy: Pair(background: 0xD9C59A, foreground: 0x2A1A17),
        highlight: Pair(background: 0xE6D3A8, foreground: 0x8A100B),
        // Brighter red than light mode, because 8A100B nearly disappears on the dark page.
        masteryWeak: 0xC23A2F, masteryMid: 0xC9A85F, masteryStrong: 0x3E7A4C, masteryNew: 0xBDB3A3,
        textAccent: 0xD9C59A)

    /// Every place text sits on a color, for the 4.5:1 contrast check.
    var textPairs: [(name: String, foreground: UInt32, background: UInt32)] {
        var pairs: [(name: String, foreground: UInt32, background: UInt32)] = []
        for (name, text) in [("textPrimary", textPrimary), ("textSecondary", textSecondary),
                             ("textMuted", textMuted), ("textAccent", textAccent)] {
            pairs.append(("\(name) on background", text, background))
            pairs.append(("\(name) on surface", text, surface))
        }
        pairs.append(("textOnHeader on header", textOnHeader, headerBackground))
        pairs.append(("accentOnPrimary on header", accentOnPrimary, headerBackground))
        pairs.append(("textOnHeader on primary button", textOnHeader, primary))
        pairs.append(("textOnHeader on pressed button", textOnHeader, primaryPressed))
        for (name, pair) in [("again", again), ("hard", hard), ("good", good), ("easy", easy), ("highlight", highlight)] {
            pairs.append(("\(name) button", pair.foreground, pair.background))
        }
        return pairs
    }
}

/// The WCAG 2.1 contrast ratio between two colors, from 1 (same) to 21 (black on white).
nonisolated enum Contrast {
    static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Relative luminance: each channel is converted from sRGB to linear light,
    /// then weighted by how bright the eye sees red, green and blue.
    static func luminance(_ hex: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
}

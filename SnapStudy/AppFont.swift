import SwiftUI
import UIKit

/// Atkinson Hyperlegible, the app's text font. Braille Institute designed it so letters
/// are easy to tell apart (a lowercase l, a capital I and a 1 all look different),
/// which helps low-vision readers. It scales with Dynamic Type like any system font.
extension Font {
    private static let atkinsonRegular = "AtkinsonHyperlegible-Regular"
    private static let atkinsonBold = "AtkinsonHyperlegible-Bold"

    /// False until the font files are in the app, so a missing file falls back to the system font
    /// instead of showing nothing.
    private static let hasAtkinson = UIFont(name: atkinsonRegular, size: 12) != nil

    /// The size iOS uses for each text style at the default text size.
    private static func baseSize(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline: 17
        case .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    /// Atkinson comes in regular and bold, so any weight from medium up uses bold.
    /// Headlines are bold by default, like the system headline is semibold.
    static func app(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        let bold: Bool
        switch weight {
        case .ultraLight, .thin, .light: bold = false
        case .regular: bold = style == .headline
        default: bold = true
        }
        guard hasAtkinson else { return .system(style, weight: bold ? .bold : .regular) }
        return .custom(bold ? atkinsonBold : atkinsonRegular, size: baseSize(for: style), relativeTo: style)
    }

    /// A specific point size that still grows with Dynamic Type, for text that was a fixed size.
    static func app(size: CGFloat, relativeTo style: Font.TextStyle = .body, bold: Bool = false) -> Font {
        guard hasAtkinson else { return .system(size: size, weight: bold ? .bold : .regular) }
        return .custom(bold ? atkinsonBold : atkinsonRegular, size: size, relativeTo: style)
    }
}

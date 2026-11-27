import Foundation

/// The Appearance choice in Settings. Plain Swift with no SwiftUI, so it is unit
/// tested and the widget extension can read the same stored value.
nonisolated enum ThemeChoice: String, CaseIterable, Identifiable {
    case classic
    case heights
    case heightsAlwaysLight

    /// The @AppStorage key, also mirrored into the App Group for the widget.
    static let storageKey = "appearance.theme"

    /// Classic until Heights is approved.
    static let defaultChoice = ThemeChoice.classic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .heights: "Heights"
        case .heightsAlwaysLight: "Heights: always light"
        }
    }

    /// Reads a stored value. Anything unknown or missing falls back to the default,
    /// so a typo or an older build can never leave the app without a theme.
    init(stored: String?) {
        self = stored.flatMap(ThemeChoice.init(rawValue:)) ?? ThemeChoice.defaultChoice
    }

    /// Which set of colors to draw with. Heights follows the system's dark mode
    /// unless the person picked "always light".
    func variant(isDark: Bool) -> ThemeVariant {
        switch self {
        case .classic: .classic
        case .heights: isDark ? .heightsNight : .heightsLight
        case .heightsAlwaysLight: .heightsLight
        }
    }
}

/// The three concrete looks a screen can be drawn in.
nonisolated enum ThemeVariant: Equatable {
    case classic
    case heightsLight
    case heightsNight
}

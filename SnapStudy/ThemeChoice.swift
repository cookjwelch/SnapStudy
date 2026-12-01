import Foundation

/// The Appearance choice in Settings. Plain Swift with no SwiftUI, so it is unit
/// tested and the widget extension can read the same stored value.
nonisolated enum ThemeChoice: String, CaseIterable, Identifiable {
    // Listed in the order the Appearance picker shows them.
    case indexCard
    case classic
    case heights
    case heightsAlwaysLight

    /// The @AppStorage key, also mirrored into the App Group for the widget.
    static let storageKey = "appearance.theme"

    /// Index Card, to match the app icon. Only fresh installs and people who never
    /// touched the picker get it; a stored choice is always kept.
    static let defaultChoice = ThemeChoice.indexCard

    /// The @AppStorage key for "Atkinson Hyperlegible" in Index Card. Off means SF Pro.
    static let hyperlegibleKey = "appearance.hyperlegible"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .indexCard: "Index Card"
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

    /// Which set of colors to draw with. Index Card and Heights follow the system's
    /// dark mode, unless the person picked Heights "always light".
    func variant(isDark: Bool) -> ThemeVariant {
        switch self {
        case .indexCard: isDark ? .indexCardNight : .indexCardLight
        case .classic: .classic
        case .heights: isDark ? .heightsNight : .heightsLight
        case .heightsAlwaysLight: .heightsLight
        }
    }
}

/// The concrete looks a screen can be drawn in.
nonisolated enum ThemeVariant: Equatable {
    case indexCardLight
    case indexCardNight
    case classic
    case heightsLight
    case heightsNight
}

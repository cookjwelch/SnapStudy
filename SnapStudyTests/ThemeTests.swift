import Testing
import Foundation
import SwiftUI
@testable import SnapStudy

struct ThemeChoiceTests {
    @Test func indexCardIsTheDefaultForFreshInstalls() {
        #expect(ThemeChoice(stored: nil) == .indexCard)
    }

    @Test func indexCardIsFirstInThePicker() {
        #expect(ThemeChoice.allCases.first == .indexCard)
        #expect(ThemeChoice.indexCard.title == "Index Card")
    }

    /// Someone who already picked a look keeps it when the default changes.
    @Test func aStoredChoiceIsKept() {
        #expect(ThemeChoice(stored: "classic") == .classic)
        #expect(ThemeChoice(stored: "heights") == .heights)
        #expect(ThemeChoice(stored: "heightsAlwaysLight") == .heightsAlwaysLight)
    }

    @Test func unknownStoredValuesFallBackToTheDefault() {
        #expect(ThemeChoice(stored: "") == .indexCard)
        #expect(ThemeChoice(stored: "neon") == .indexCard)
    }

    @Test func indexCardFollowsDarkMode() {
        #expect(ThemeChoice.indexCard.variant(isDark: false) == .indexCardLight)
        #expect(ThemeChoice.indexCard.variant(isDark: true) == .indexCardNight)
    }

    /// Index Card is SF Pro unless Atkinson Hyperlegible is switched on. The switch never touches Classic or Heights.
    @Test func hyperlegibleOnlyChangesIndexCard() {
        #expect(Theme.resolve(.indexCard, colorScheme: .light).fontFamily == .system)
        #expect(Theme.resolve(.indexCard, colorScheme: .dark, hyperlegible: true).fontFamily == .atkinson)
        #expect(Theme.resolve(.classic, colorScheme: .light, hyperlegible: false).fontFamily == .atkinson)
        #expect(Theme.resolve(.heights, colorScheme: .light, hyperlegible: true).fontFamily == .playfair)
    }

    @Test func storedValuesRoundTrip() {
        for choice in ThemeChoice.allCases {
            #expect(ThemeChoice(stored: choice.rawValue) == choice)
        }
    }

    @Test func heightsFollowsDarkMode() {
        #expect(ThemeChoice.heights.variant(isDark: false) == .heightsLight)
        #expect(ThemeChoice.heights.variant(isDark: true) == .heightsNight)
    }

    @Test func alwaysLightIgnoresDarkMode() {
        #expect(ThemeChoice.heightsAlwaysLight.variant(isDark: true) == .heightsLight)
    }

    @Test func classicLooksTheSameInBothModes() {
        #expect(ThemeChoice.classic.variant(isDark: false) == .classic)
        #expect(ThemeChoice.classic.variant(isDark: true) == .classic)
    }

    @Test func choiceIsMirroredToTheSharedStorage() {
        let name = "ThemeChoiceTests.\(UUID().uuidString)"
        guard let app = UserDefaults(suiteName: name + ".app"), let shared = UserDefaults(suiteName: name + ".shared") else {
            Issue.record("Could not create test UserDefaults")
            return
        }
        // Nothing stored yet: the widget still gets a valid choice.
        SharedDefaults.mirrorTheme(from: app, to: shared)
        #expect(shared.string(forKey: ThemeChoice.storageKey) == "indexCard")

        app.set(ThemeChoice.heights.rawValue, forKey: ThemeChoice.storageKey)
        SharedDefaults.mirrorTheme(from: app, to: shared)
        #expect(shared.string(forKey: ThemeChoice.storageKey) == "heights")

        app.removePersistentDomain(forName: name + ".app")
        shared.removePersistentDomain(forName: name + ".shared")
    }
}

struct HeightsContrastTests {
    @Test func blackOnWhiteIsTheMaximum() {
        #expect(abs(Contrast.ratio(0x000000, 0xFFFFFF) - 21) < 0.01)
        #expect(abs(Contrast.ratio(0x8A100B, 0x8A100B) - 1) < 0.01)
    }

    /// Every text color in Heights reads at 4.5:1 or better on what it sits on.
    @Test(arguments: [HeightsPalette.light, HeightsPalette.night])
    func everyTextPairPassesWCAG(palette: HeightsPalette) {
        for pair in palette.textPairs {
            let ratio = Contrast.ratio(pair.foreground, pair.background)
            #expect(ratio >= 4.5, "\(pair.name) is only \(String(format: "%.2f", ratio)):1")
        }
    }
}

struct IndexCardContrastTests {
    /// Every text color in Index Card reads at 4.5:1 or better on what it sits on.
    @Test(arguments: [IndexCardPalette.light, IndexCardPalette.night])
    func everyTextPairPassesWCAG(palette: IndexCardPalette) {
        for pair in palette.textPairs {
            let ratio = Contrast.ratio(pair.foreground, pair.background)
            #expect(ratio >= 4.5, "\(pair.name) is only \(String(format: "%.2f", ratio)):1")
        }
    }

    /// The widget draws Index Card from the same colors, so its text pairs pass too.
    @Test(arguments: [IndexCardPalette.light, IndexCardPalette.night])
    func widgetColorsPassWCAG(palette: IndexCardPalette) {
        for pair in palette.widgetPalette.textPairs {
            let ratio = Contrast.ratio(pair.foreground, pair.background)
            #expect(ratio >= 4.5, "widget \(pair.name) is only \(String(format: "%.2f", ratio)):1")
        }
    }
}

import Testing
import Foundation
@testable import SnapStudy

struct ThemeChoiceTests {
    @Test func classicIsTheDefault() {
        #expect(ThemeChoice(stored: nil) == .classic)
    }

    @Test func unknownStoredValuesFallBackToClassic() {
        #expect(ThemeChoice(stored: "") == .classic)
        #expect(ThemeChoice(stored: "neon") == .classic)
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
        #expect(shared.string(forKey: ThemeChoice.storageKey) == "classic")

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

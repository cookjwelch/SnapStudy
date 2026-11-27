# SnapStudy Phase D: the Heights theme

Read CLAUDE.md and the ground rules in Part 0 of MOONSHOTS.md first. They apply here: a separate branch, a way to switch the change off, a plan before each milestone, and no em dashes in comments, docs or UI text.

## Goal

Give the whole app one polished, collegiate look called Heights: warm ivory backgrounds, deep maroon and soft gold, a serif display font for headings and questions, and clean system text for everything else. It should feel like a premium study app, not a default SwiftUI template.

The review screen mockup is the reference. Its exact values are below. Every other screen should look like it belongs to the same family.

Heights uses colors and a mood inspired by campus, with no school logos, crests, mascots or mottos. Keep it that way, so it never reads as official university branding.

---

## Part 0. Rules specific to this phase

- Work on the branch `moonshot/heights-theme`, created from the latest `main`. If we're on `main` or another branch, stop and tell me.
- Build it as a theme system, not hard-coded colors. Settings gets an Appearance section with a picker that offers Classic and Heights. Classic is today's look and must stay pixel-identical to it. Heights is the new look.
- The picker is the off switch. It defaults to Classic until I approve Heights, then we change the default.
- Store the choice with `@AppStorage("appearance.theme")`, and mirror it to the App Group defaults so the widget can follow it.
- No behavior changes. This phase only touches how things look. If a view's layout has to change to fit the theme, keep every control, label and flow the same.

---

## Part 1. The theme system

Create `Theme.swift`:

```swift
struct Theme: Equatable {
    // Surfaces
    var background: Color
    var surface: Color          // cards, sheets, list rows
    var surfaceBorder: Color
    var headerBackground: Color // top band on main screens

    // Brand
    var primary: Color          // main actions, labels
    var primaryPressed: Color
    var accent: Color           // decorative gold: rules, bars, highlights
    var accentOnPrimary: Color  // gold that reads on the header

    // Text
    var textPrimary: Color
    var textSecondary: Color
    var textMuted: Color
    var textOnHeader: Color

    // Ratings (background, foreground)
    var again: (Color, Color)
    var hard: (Color, Color)
    var good: (Color, Color)
    var easy: (Color, Color)

    // Mastery (concept map, stats, deck detail)
    var masteryWeak: Color
    var masteryMid: Color
    var masteryStrong: Color
    var masteryNew: Color

    // Shape and type
    var cardRadius: CGFloat
    var buttonRadius: CGFloat
    var displayFont: (CGFloat, Font.TextStyle) -> Font   // serif headings and questions
    var bodyFont: (Font.TextStyle) -> Font
}
```

Tuples can't be `Equatable` automatically, so make the rating pairs a small struct. Adjust the shape as needed, and keep it simple.

- Pass the theme through the SwiftUI environment (`@Environment(\.theme)`), with `.classic` and `.heights` as static values. `RootView` reads the stored choice and the color scheme, then injects the right theme.
- Add a few small reusable modifiers and views so screens don't repeat styling: `ThemedCard`, `ThemedHeader`, `RatingButtonStyle`, `ThemedSectionLabel` (the small letter-spaced caps labels) and `ThemedPrimaryButtonStyle`.
- Views read colors and fonts only from the theme, never hex values inline.

---

## Part 2. Heights tokens (light)

| Token | Value |
|---|---|
| background | #FAF6EF (ivory) |
| surface | #FFFFFF |
| surfaceBorder | #E6DCC8 |
| headerBackground | #8A100B (maroon) |
| primary | #8A100B |
| primaryPressed | #5E0B07 |
| accent | #B29D6C (gold, decorative only, never small text on ivory) |
| accentOnPrimary | #D9C59A (light gold for bars and text on maroon) |
| textPrimary | #2A1A17 |
| textSecondary | #4A3B36 |
| textMuted | #6B5A45 |
| textOnHeader | #FFFFFF |
| again | background #8A100B, text #FFFFFF |
| hard | background #F1E6D3, text #5A3A12 |
| good | background #2F5D3A, text #FFFFFF |
| easy | background #B29D6C, text #2A1A17 |
| masteryWeak | #8A100B |
| masteryMid | #C9A85F |
| masteryStrong | #3E7A4C |
| masteryNew | #BDB3A3 |
| cardRadius | 18 |
| buttonRadius | 14 |

The mastery colors also differ in lightness, so they're distinguishable without relying on hue alone. Pair each with its label or percentage anyway.

### Heights at night (dark mode)

When the system is in dark mode, Heights switches to this variant automatically. Add an Appearance option "Heights: always light" for anyone who wants light mode all the time.

| Token | Value |
|---|---|
| background | #160B0A |
| surface | #24130F |
| surfaceBorder | #3D2621 |
| headerBackground | #6E0E0A |
| primary | #C23A2F |
| primaryPressed | #9E2A21 |
| accent | #D9C59A |
| accentOnPrimary | #E6D3A8 |
| textPrimary | #F5EEE6 |
| textSecondary | #D8CBBE |
| textMuted | #B3A291 |
| textOnHeader | #FFFFFF |
| again | background #8A100B, text #FFFFFF |
| hard | background #3A2A1A, text #EBD9B8 |
| good | background #2F5D3A, text #FFFFFF |
| easy | background #D9C59A, text #2A1A17 |

Check every text color against its background for at least 4.5:1 contrast. If one fails, darken or lighten it slightly and tell me what changed.

### Typography

- The display font is Playfair Display (SemiBold 600 and Bold 700). It's free under the Open Font License. Use it for screen titles, deck names, card questions, big numbers and the italic footer line.
- Body text uses the system font (SF Pro) everywhere else: answers, buttons, labels and lists.
- Use `Font.custom("PlayfairDisplay-SemiBold", size: 26, relativeTo: .title)` so the serif scales with Dynamic Type. Check the real PostScript names in the font files.
- Section labels like QUESTION and ANSWER use the system font at 12 pt, bold, with letter spacing of about 0.14 em, in `primary` (`accent` on dark).
- If the font files aren't in the project yet, tell me. I'll download them from Google Fonts and add them, and you add the "Fonts provided by application" entries to Info.plist.

---

## Part 3. The reference screen: review session

Match these values from the mockup.

- The header band is `headerBackground` and runs under the top safe area, with 20 pt side padding. Its top row has a 44 pt round close button (white at 14% opacity, with a white X), the deck name centered in Playfair Bold at 20 pt in white, and the "3 / 12" count on the right in 14 pt semibold.
- Under the header row sits a 6 pt progress bar, a white 22% track with an `accentOnPrimary` fill and fully rounded ends.
- The card is `surface` with a 1 pt `surfaceBorder`, an 18 pt radius and the shadow `0 10 30` at 10% opacity in a warm brown (#4A2814). A 6 pt gold (`accent`) bar runs along its top edge. The padding is 28 pt on top, 24 pt on the sides and 30 pt on the bottom.
- Inside the card, the QUESTION label is followed by the question in Playfair SemiBold at 26 pt with a line height of about 1.25 in `textPrimary`. A 1 pt divider follows, then the ANSWER label and the answer in 18 pt system text with a line height of about 1.45 in `textSecondary`.
- Keep the existing 3D flip. The front shows only the question, and the back shows the question, divider and answer, as in the mockup.
- The rating row is four equal buttons, 64 pt tall with a 14 pt radius and 8 pt gaps, colored with the rating pairs. Each shows the label in 15 pt bold and the interval in 12 pt.
- The footer, centered under the buttons, reads "Keep climbing · 14 due today" in Playfair italic at 15 pt in `textMuted`.
- Add haptics: a success haptic on Good and Easy, and a light impact on Again and Hard, using `.sensoryFeedback`.
- On Good or Easy, play a brief gold shimmer along the card's top bar (about 0.4 seconds). Skip it when Reduce Motion is on.
- The session-complete screen gets a gold checkmark seal, "Session complete" in Playfair, and a maroon Done button.

---

## Part 4. Rolling it out to every screen

Apply the same family to each screen. Keep layouts and behavior as they are.

- **Login** puts the app name in Playfair Bold on ivory, with a maroon Sign In button, an outlined Create Account button and fields on white with `surfaceBorder`.
- **Home (deck list)** gets a maroon header band holding the due count in large Playfair numerals in light gold and a gold "Start Review" button. Deck rows become white cards with the deck name in Playfair, the card count in `textMuted`, and a due pill in light gold with maroon text.
- **Deck detail** shows the stat tiles (New, Learning, Mastered) as white cards with Playfair numbers in the mastery colors. The study button is maroon and full width. Card rows show the question in Playfair at 17 pt.
- **New deck flow** has scan and photo buttons in the primary styles, page thumbnails with an 18 pt radius and a thin gold border, progress text in Playfair italic ("Reading your pages…"), and draft cards shown as small themed cards.
- **Stats** uses the mastery colors in the Swift Charts chart, gold gridlines at low opacity, and Playfair chart titles.
- **Concept Map** (when on) uses the mastery colors for nodes, gold dashed lines for cross-course links, an ivory canvas and a concept sheet styled like the card.
- **Cold Call** (when on) uses the header band and card from the review screen, a gold level meter, and verdict chips in the rating colors.
- **Settings** gets themed section labels, with the Appearance picker showing small live previews of Classic and Heights.
- **Widgets** follow the stored theme. The small widget is maroon with a big light-gold count in Playfair. The medium and large widgets show an ivory card with the gold top bar and the rating colors. The lock screen widget stays system-styled.
- **System touches** set the asset catalog's AccentColor to maroon (with the dark-mode variant), apply the theme's tint to navigation bars and toggles, and make the launch screen ivory.

---

## Part 5. Milestones

- **H0.** `Theme`, the `.classic` and `.heights` values, environment injection, the Appearance picker, and the reusable modifiers. Classic must look exactly like today.
- **H1.** The review session in Heights, matching Part 3, with haptics and the shimmer. Show me screenshots of the front and back of a card in light and dark mode.
- **H2.** Login, home, deck detail and the new deck flow.
- **H3.** Stats, Settings, Concept Map, Cold Call and the widgets.
- **H4.** Dark mode across every screen, Dynamic Type checks at the largest sizes, VoiceOver labels unchanged, the contrast check from Part 2, and the system touches.

**Phase D is done when** every screen uses theme values with no inline hex colors, Classic still looks exactly like today, Heights matches the reference review screen, dark mode works everywhere, and switching themes in Settings updates the whole app instantly, the widget included.

---

## Part 6. Human steps (tell me when we reach them)

- Download Playfair Display from Google Fonts and add the SemiBold, Bold and Italic .ttf files to the app target and the widget extension target.
- Make a new app icon in Icon Composer: a maroon background with a light gold outline of a flashcard and a small spark. Then add it to the project.
- Before the demo, set Appearance to Heights on the demo phone, and check one session in light mode and one in dark mode.

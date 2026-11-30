# Index Card theme (the new default look)

Read CLAUDE.md, the Part 0 ground rules in MOONSHOTS.md, and HEIGHTS_THEME.md first. This phase adds a third theme to the theme system built in the Heights phase and makes it the default for new installs.

## Goal

Make the whole app look like the app icon: a crisp white index card with a red header line and light blue rules, on a bright blue brand color. It should feel friendly, clean and instantly "flashcards," and it should match the icon on the home screen.

Reference mockups (home, review, Cold Call and dark mode) are on the "Index Card theme" page of the SnapStudy Skins design canvas. The exact values are below, so you don't need the canvas to build it.

---

## Part 0. Rules for this phase

- Work on the branch `moonshot/index-card-theme`, created from the latest `main`. If we're on `main` or another branch, stop and tell me.
- Add `.indexCard` next to `.classic` and `.heights`. Don't change Classic or Heights.
- The Appearance picker gains "Index Card" as the first option. New installs default to Index Card. Anyone who already picked a theme keeps it, so only change the `@AppStorage` default value, never overwrite a stored choice.
- Index Card uses the system font (SF Pro). No font files to bundle.
- Views read colors and fonts only from the theme. No inline hex values.
- No em dashes in comments, docs or UI text.

---

## Part 1. Tokens

### Light

| Token | Value | Notes |
|---|---|---|
| brand | #2F5BFF | Header band, primary buttons, labels, scan button |
| brandPressed | #1E3FCC | Pressed state, text on tinted pills |
| background | #F3F6FF | Pale blue desk behind the cards |
| surface | #FFFFFF | Cards |
| surfaceBorder | #D9E2FF | 1 pt card border |
| headerRule | #F0565A | The red line on every card |
| ruleLine | #DCE5FF | Light blue ruled lines (decorative) |
| tint | #E3EAFF | Due pills, the "deck behind" peek, secondary fills |
| textPrimary | #14213D | Navy ink |
| textSecondary | #3A4766 | Answers, body text |
| textMuted | #5B6785 | Counts, footers |
| textOnBrand | #FFFFFF | |
| answerLabel | #D63A3F | The ANSWER label (red ink) |
| success | #1B7F45 | Done checkmark |
| again | #D63A3F bg, #FFFFFF text | |
| hard | #FFE9B8 bg, #6B4A00 text | |
| good | #1B7F45 bg, #FFFFFF text | |
| easy | #DCE6FF bg, #1E3FCC text | |
| masteryWeak / Mid / Strong / New | #D63A3F / #E5A100 / #1B7F45 / #B8C2DC | Concept map and stats |
| cardRadius | 20 (large cards), 14 (list cards) | |
| buttonRadius | 14 (ratings), full pill for primary actions | |

### Dark (switches automatically with the system)

| Token | Value |
|---|---|
| brand | #8FA6FF (labels, accents), header band #16246B |
| background | #0C1230 |
| surface | #18204A |
| surfaceBorder | #2A3670 |
| headerRule | #FF6B6F |
| ruleLine | #26305F |
| tint | #23306B |
| textPrimary | #EEF2FF |
| textSecondary | #C4CCE8 |
| textMuted | #9AA4C8 |
| answerLabel | #FF8A8D |
| again | #D63A3F bg, #FFFFFF text |
| hard | #4A3A14 bg, #FFD98A text |
| good | #1B7F45 bg, #FFFFFF text |
| easy | #23306B bg, #B9C8FF text |

Check every text color against its background for at least 4.5:1 contrast (3:1 for text 18 pt and larger, or 14 pt bold and larger). If one fails, adjust it slightly and tell me what changed. The ruled lines are decorative and exempt.

### Type

- Screen titles: system, 28 pt, heavy.
- Card questions: system, 24 pt, bold, tight tracking.
- Answers and body: system, 18 pt, regular.
- Section labels (QUESTION, ANSWER, YOUR DECKS): system, 12 pt, bold, letter spacing about 0.14 em. QUESTION uses `brand`, ANSWER uses `answerLabel`.
- Big numbers (the due count): system, 44 pt, heavy, rounded design.
- Everything uses Dynamic Type text styles with these as the default sizes.

---

## Part 2. Components

Build these once and reuse them. They're what makes the theme feel like index cards everywhere.

### RuledCard

The core component, used for review cards, Cold Call, the home due card and the concept sheet.

- A `surface` rectangle with `cardRadius`, a 1 pt `surfaceBorder`, and a soft shadow (navy at 10% opacity, radius about 14, y offset about 8).
- An optional header area (label and question) on plain white.
- A 3 pt `headerRule` line across the full width under the header.
- A ruled area below with `ruleLine` lines, 2 pt thick, every `ruleSpacing` points. Draw the lines with a `Canvas` background.
- `ruleSpacing` is 34 pt at the default text size and scales with `@ScaledMetric`. Set the answer text's line spacing so each line of text sits on a rule: `lineSpacing = ruleSpacing - font line height`. Best effort is fine; the rules are decorative.
- At accessibility text sizes (`dynamicTypeSize.isAccessibilitySize`), hide the rules and keep the red line, so big text never collides with lines.

### SpeechCard

A `RuledCard` with a speech-bubble tail at the bottom left, the same shape as the app icon. Write the tail as a custom `Shape` (a triangle from about 12% to 30% of the card's width, pointing down and slightly left, about 52 pt tall). Used for the spoken question in Cold Call.

### DeckCard

A list card for the home screen and deck lists. White, 14 pt radius, a 3 pt red line about 12 pt from the top, the deck name in 17 pt bold, the card count in `textMuted`, and a due pill (`tint` background, `brandPressed` text) or a green "Done" check when nothing is due. Behind each card, a 20 pt tall `tint` strip peeks out the top, inset 10 pt on each side, so every deck looks like a small stack.

### HeaderBand

A `brand` background that runs under the top safe area, with white title text and 44 pt round buttons in white at 18% opacity.

### Buttons

- Primary: a full pill in `brand` with white text, 44 pt or taller.
- Secondary: a white pill with a 1.5 pt `brand` border and `brand` text.
- Scan: a 64 pt `brand` circle with a white scan icon, floating bottom right on the home screen, with a soft brand-colored shadow.
- Rating buttons: 64 pt tall, the rating colors above, label 15 pt bold and interval 12 pt.

---

## Part 3. Screens

- **Home.** A HeaderBand with "Today" and the account button. Inside the band, a RuledCard with the big due count in `brand`, "cards due today," and two buttons: "Start review" (primary) and "Cold call me" (secondary, only when the Cold Call flag is on). Below the band, a YOUR DECKS label and the decks as DeckCards. The floating Scan button opens the new deck flow.
- **Review.** A HeaderBand with the close button, deck name, "3 / 12," and a white progress bar on a 25% white track. The card is a RuledCard: question on white, red line, answer on the ruled area. Keep the existing flip. The front shows the question and an empty ruled area, the back adds the ANSWER label and answer. Then the rating row and a "14 due today" footer in `textMuted`.
- **Cold Call.** A full `brand` background. Progress dots, with the current one wider, and a tone chip (like "Socratic") at the top. The spoken question appears in a SpeechCard with a "PROFESSOR ASKS" label. Under it, "YOU'RE SAYING" and the live transcript in white. The level meter is white bars near the bottom, then a big white "I'm done" pill with `brand` text and the small hint "Or pause for 2 seconds."
- **New deck flow.** Page thumbnails get a 14 pt radius and a 1 pt border. AI draft cards are shown as small RuledCards. Progress text reads "Reading your pages…" and "Writing your cards…" in `textMuted`.
- **Deck detail, Stats, Concept Map, Settings.** Use the same family: DeckCard-style rows, RuledCard sheets, `brand` charts with mastery colors, light blue gridlines.
- **Widgets.** The small widget is `brand` with the big white due count. The medium and large widgets show a RuledCard with the next question and the rating buttons. They follow the stored theme like the Heights widget does.
- **System.** Set the asset catalog's AccentColor to `brand` (with the dark variant), and the launch screen background to `brand`. The app icon is already the matching blue index card.

---

## Part 4. Milestones

- **I0.** `.indexCard` tokens (light and dark) in the theme system, the Appearance picker with Index Card first, and the new default for fresh installs. Classic and Heights unchanged.
- **I1.** RuledCard, SpeechCard, DeckCard, HeaderBand and the button styles, with SwiftUI previews of each in light and dark.
- **I2.** Home, review and Cold Call screens. Show me screenshots of the review card front and back in light and dark mode.
- **I3.** The remaining screens, widgets, AccentColor and launch screen, plus the contrast check, Dynamic Type at the largest sizes, and VoiceOver labels unchanged.

Commit after each milestone with a short message like `I1: ruled card components`.

**This phase is done when** a fresh install opens in Index Card, every screen uses theme values with no inline hex colors, the review card's answer text sits on the ruled lines at default text size, dark mode works everywhere, switching to Classic or Heights still works instantly, and the widget matches.

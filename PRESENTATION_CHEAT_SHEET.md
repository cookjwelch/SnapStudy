# SnapStudy presentation cheat sheet

One line to open with: "SnapStudy turns a photo of your notes into flashcards, then schedules each review for the moment you are about to forget it."

## The pipeline (30 seconds)

1. VisionKit document camera, wrapped for SwiftUI (`DocumentScannerView`).
2. Vision framework reads the text on the device. PDFs use their built-in text.
3. Pages with almost no text (diagrams) go to Gemini as images (`PagePlanner`).
4. Gemini returns flashcards as structured JSON that decodes straight into Swift types.
5. The scheduler decides when each card comes back. Everything syncs through Firestore.

## 1. The scheduler (modified SM-2, written by hand)

- Again: back in 10 minutes, a lapse is counted, ease drops by 0.2.
- First success: 1 day (3 if Easy). Second: 6 days (3 if Hard, 8 if Easy).
- After that: interval times a multiplier. Hard is 1.2, Good is the card's ease, Easy is ease times 1.3. It always grows by at least a day.
- Ease follows the SM-2 formula and never goes below 1.3.
- Due dates land at the start of the day. Mastered means an interval of 21 days or more.
- **Why it is good:** one pure function with `now` and `calendar` passed in, so it is fully unit tested with no Firebase and no real clock.

## 2. Concept Map (Labs)

- Two Gemini passes: concepts per deck, then merges and links across decks.
- `ConceptGraphCleaner` fixes the AI output: aliases, duplicate merges, at most 6 links per node, 200 links and 120 nodes overall.
- `ForceLayout` is a force-directed graph layout written from scratch: connected nodes pull together, all nodes push apart, hubs draw bigger. It is deterministic (same input, same picture) and tested for no overlaps.
- Dot color comes from live mastery, computed from the cards' schedules, so studying changes the map.
- **If asked why not a library:** I wanted to understand it, and it is about 150 lines.

## 3. Cold Call (a main feature, natural voice by default)

- A "professor" asks a card out loud, you answer by voice, Gemini grades it.
- **Rules live in plain Swift (`ColdCallPolicy`), not in the AI:** a give-up ("I don't know") skips the AI and counts as Again. Incorrect is always Again. Partial is capped at Hard. At most one follow-up per card, and after a follow-up the best rating is Hard.
- The AI judges meaning, the code decides what the rating is. That keeps grading predictable and testable.
- Queue: due cards first, then the ones you know least.
- Speed: questions are reworded in one batch while you pick options, and low "thinking" settings cut the grading wait to about 2 seconds.
- Simulator note: the microphone crashes the Simulator, so answers are typed there. Use the real phone for voice.

**Why out loud (say this):** "Psychologists call it the production effect. Saying an answer out loud makes it more memorable than reading it silently, because you remember saying it. The research also says the boost comes from contrast, so SnapStudy mixes silent flashcards with spoken Cold Call instead of making everything spoken. And answering from memory, out loud, is retrieval practice, one of the strongest study techniques we know."

**Never the same question twice (say this, then tap Ask it another way):** "It doesn't just read your flashcards back to you. Each card remembers the last three ways it was asked, and Gemini is told not to reuse them, so you have to recall the idea instead of recognizing the wording. If a question doesn't land, I tap Ask it another way." Grading still checks against the original card, and if Gemini is down it falls back to the last natural wording, so it never stalls.

## 4. The natural voice, and the static bug

- Gemini text-to-speech, voice "Charon". Questions are fetched ahead of time, feedback is streamed.
- **Story worth telling:** every whole clip ended with a short loud burst. I measured clip edges, found the pattern, and wrote a trimmer that finds the silence before the burst and cuts there. Streamed clips do not have the burst, so they are held back 0.6 seconds and ended the same way.
- I first tried the Live API, but it answered the questions instead of reading them, so I switched to the text-to-speech model.
- If the Wi-Fi is bad it falls back to the iPhone voice.

## 5. Siri, Shortcuts, Spotlight and the widget (Labs)

- App Intents: Start Review, Cards Due, Cold Call Me, Open Concept Map. Decks are App Entities, indexed in Spotlight.
- The widget cannot use Firebase, so the app writes a small snapshot file into a shared App Group folder, and widget buttons write ratings to a queue file. The app applies the queue when it opens.
- **Lesson learned:** I first used UserDefaults, but it reaches disk a few seconds late, so the widget showed the previous tap. Atomic JSON files fixed it. Turning off the widget's default blur transition fixed the last stale-frame problem.

## 6. Themes (Appearance in Settings)

- One `Theme` value (colors, radii, fonts) goes into the SwiftUI environment. Screens read the theme and never hard-code a color.
- **Index Card is the default, and it matches the app icon:** a white index card with a red line and light blue rules, on bright blue. Each deck looks like a small stack of cards, and Cold Call shows the professor's question in the icon's speech bubble.
- **The ruled lines are drawn in code** with a SwiftUI `Canvas`. A small tested calculation (`RuledLayout`) sets the line spacing so the answer text sits exactly on the rules, like handwriting. At the largest text sizes the rules step aside so big text never collides with them.
- Classic (the original look) and Heights (maroon, gold and ivory with Playfair Display) are still one tap away in Settings. Anyone who already picked a look keeps it.
- Unit tests check every Index Card and Heights text color for at least 4.5:1 contrast. They caught three: a Heights night color, the red ANSWER label on the pale blue page, and a muted white on the blue Cold Call screen.
- Switching themes changes the whole app and the widget at once. The launch screen and accent color match the icon too.

## 7. Accessibility by design

Say it this way: "Accessibility isn't a setting you have to find. It's how the app is built."

- **Readable your way.** Index Card uses SF Pro, Apple's system font, and one switch under Appearance changes it to Atkinson Hyperlegible, a typeface from the Braille Institute where letters like I, l and 1 can't be confused. Classic always uses Atkinson.
- **Dynamic Type everywhere.** Text grows with the phone's text size. At the largest sizes layouts restack: the due card's buttons stack, deck badges move under the deck name, the floating Scan button moves into the toolbar, the rating buttons become a 2 by 2 grid, and long cards scroll instead of being cut off.
- **VoiceOver reads what matters.** The flashcard reads only the side that is showing, so the answer is never spoiled. Rating buttons say the full result ("Good. Next review in 1 day."). Deck rows read as one sentence. Charts read bar by bar. The Concept Map has a List view that works without seeing the graph.
- **Cold Call is study without a screen.** The professor reads each question aloud, you answer out loud, and the AI grades the meaning, so a blind student can study a whole deck by voice.
  - VoiceOver focus follows the session. When the professor finishes speaking, focus moves to Answer out loud, then to the result ("Correct. Back in 6 days."), then to Next question. Nobody has to hunt for the next button.
  - With VoiceOver on, the microphone only listens after a double tap, so VoiceOver's own voice is never recorded as an answer.
  - Typing is always one tap away.
  - **No hidden switch.** Cold Call is a main feature with the natural voice on by default, and for VoiceOver users "Hey Siri, cold call me in SnapStudy" works without turning anything on.
  - **Two swipes from launch.** Home has a "Cold call me" button on the due card, right under the due count, and the "Today", "YOUR DECKS" and "Cards" headings work with the VoiceOver rotor.
- **Respects system settings.** Reduce Motion turns the card flip into a fade and skips the shimmer. Index Card and Heights colors pass a 4.5:1 contrast unit test.

**Live demo tip:** in the iPhone's Settings, go to Accessibility, then Accessibility Shortcut, and pick VoiceOver. Triple-clicking the side button then turns VoiceOver on and off on stage.

## Safety net (say this if asked about risk)

- Experimental features (Concept Map, Siri and Widgets) sit behind Labs toggles and are fully hidden when off. Cold Call graduated from Labs once it was stable.
- New Firestore data only adds optional fields, so old versions keep working.
- Tags `demo-safe-1` to `demo-safe-12` mark known-good versions to roll back to.
- 143 unit tests cover the scheduler, graph cleanup, layout, grading rules, Cold Call wording history, ruled-line spacing, audio trimming, widget storage and contrast.

## Likely questions

- **Why Gemini?** Structured JSON output means the cards decode directly, and Firebase AI Logic keeps the API key out of the app.
- **Is the data private?** Firestore rules allow only the signed-in user to read their own documents. OCR happens on the device.
- **What if the AI fails?** Card generation shows an error state and a retry. Cold Call falls back to manual rating. Voice falls back to the iPhone voice.
- **What was hardest?** The audio static (found by measuring, not guessing) and the widget redraw lag.

## Demo order (suggested)

1. Home screen: the due card with Start review and Cold call me, and the decks as small card stacks. Point out that the look matches the app icon.
2. Tap the round blue Scan button and scan the printed slide live, then generate, edit and save.
3. Review a few cards and point at the interval under each button.
4. Stats, then Concept Map and tapping a weak concept.
5. Cold Call on one deck.
6. **Accessibility by design (about 45 seconds):** triple-click to turn on VoiceOver, swipe through a deck row and a flashcard, then show one Cold Call turn where focus jumps to the result and Next question on its own. Triple-click to turn it off.
7. Say "Hey Siri" or show the widget.
8. Switch Appearance to Heights and back. Optionally flip the Atkinson Hyperlegible switch to show the font change.

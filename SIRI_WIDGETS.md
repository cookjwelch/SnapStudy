# SnapStudy Phase C: Siri, Shortcuts, Spotlight and an Interactive Widget

Read CLAUDE.md and the ground rules in Part 0 of MOONSHOTS.md first. They apply here unchanged: a separate branch, a Labs toggle, data that stays backward compatible, and a plan before each milestone.

## Goal

Make SnapStudy feel built into the iPhone.

1. App Intents let me start studying by voice, from the Shortcuts app and from Spotlight, without opening the app first.
2. The existing home screen widget becomes interactive, so I can flip and answer a due card right on the home screen.

### What I will demo

With the phone on the home screen, I say "Hey Siri, quiz me on Fixed Income in SnapStudy" and the app opens straight into a review of that deck. Then I go back to the home screen, tap the widget to reveal an answer, tap "Got it", and the next due card slides in while the count drops by one.

---

## Part 0. Rules specific to this phase

- Work on the branch `moonshot/siri-widgets`, created from the latest `main` after the previous phase has been merged and tagged. If we're on `main` or on another moonshot branch, stop and tell me.
- Add the Labs toggle `LabsKey.siriAndWidgets = "labs.siriAndWidgets"`. It defaults to off.
- The widget extension can't read the app's normal `UserDefaults`, so mirror this flag (and the Cold Call flag) into the shared App Group defaults whenever it changes. Intents and the widget read it from there.
- When the flag is off, intents still exist, because App Shortcuts are declared statically. They reply with "Turn on Siri and Widgets in SnapStudy's Labs settings." and do nothing else. The widget shows exactly what it shows today.
- The widget extension must never import Firebase. It reads and writes only the shared App Group snapshot and queue described below.
- Never use em dashes in comments, docs or UI text.

---

## Part 1. Shared data between the app and the widget

The app already has an App Group and shared storage for the existing due-count widget. Read that code first and extend it. Don't create a second mechanism.

### Snapshot (written by the app, read by the widget and intents)

```swift
struct WidgetCard: Codable, Hashable, Identifiable {
    var id: String          // Firestore card id
    var deckId: String
    var deckTitle: String
    var front: String
    var back: String
}

struct StudySnapshot: Codable {
    var updatedAt: Date
    var dueCount: Int
    var nextDue: [WidgetCard]                     // up to 10, oldest due first
    var decks: [DeckSummary]                      // id, title, dueCount, for intents
    var revealedCardId: String?                   // widget flip state
}
```

- `DeckStore` rewrites the snapshot whenever `cards` or `decks` change. Debounce it to at most once every 2 seconds, then call `WidgetCenter.shared.reloadAllTimelines()`.
- Card text in the snapshot is truncated to 140 characters, which is plenty for a widget.

### Pending ratings queue (written by the widget, drained by the app)

```swift
struct PendingRating: Codable, Hashable {
    var cardId: String
    var rating: Int          // Rating.rawValue
    var ratedAt: Date
}
```

- Widget buttons append to this queue in App Group defaults and remove the card from `nextDue` locally, so the widget updates instantly without the app running.
- The app drains the queue when it launches and every time it enters the foreground. For each entry, it finds the card in `DeckStore`, applies `Scheduler.review(card, rating:, now: ratedAt)`, saves it, and writes a review log entry with the optional field `source: "widget"`. Then it clears the queue.
- Skip entries whose card no longer exists. Skip duplicates (the same card id rated twice before draining) by keeping the earliest one.
- Put the queue read, append and clear logic in a small pure type, `PendingRatingQueue`, and unit test it with an in-memory `UserDefaults(suiteName:)`.

---

## Part 2. App Intents (Siri, Shortcuts and Spotlight)

Put these in an `Intents` folder in the app target.

### Deck entity

- `DeckEntity: AppEntity` has an id, a title and a due count. Its display representation shows the title and "N due" as the subtitle.
- `DeckQuery: EntityStringQuery` reads decks from the snapshot. `entities(matching:)` does a case-insensitive contains match on the title, so "fixed income" finds "Fixed Income Module 9". `suggestedEntities()` returns every deck.
- Make `DeckEntity` conform to `IndexedEntity`, and index the decks with `CSSearchableIndex.default().indexAppEntities(_:)` whenever the snapshot changes, so decks show up in Spotlight. Check the installed SDK for the exact call.

### Intents

1. **`StartReviewIntent`** has an optional `deck: DeckEntity` parameter. It opens the app into a review session of that deck's due cards, or of all due cards when no deck is given. If nothing is due, it opens practice mode for that deck and says so in its dialog.
2. **`DueCountIntent`** answers "You have 14 cards due, 6 in Fixed Income." without opening the app, by reading the snapshot. It also returns a small snippet view showing the counts per deck.
3. **`ColdCallIntent`** (only when the Cold Call flag is on) has an optional deck parameter and opens straight into a Cold Call session. When the Cold Call flag is off, it says "Turn on Cold Call in Labs settings first."
4. **`OpenConceptMapIntent`** (only when the Concept Map flag is on) opens the map.

Navigation from intents:
- Add a `@MainActor @Observable final class AppRouter` with a `pending: Route?` property, where `Route` is an enum such as `.review(deckId: String?)`, `.coldCall(deckId: String?)` or `.conceptMap`.
- Intents that open the app set `AppRouter.shared.pending` in `perform()`. Use the open-app mechanism the installed SDK recommends (`openAppWhenRun`, or `OpenIntent` / supported modes on newer SDKs).
- `RootView` watches the router and presents the matching screen once the user is signed in and `DeckStore` has loaded. If the user isn't signed in, it shows the login screen and keeps the route pending until they are.

### App Shortcuts (the Siri phrases)

Create `SnapStudyShortcuts: AppShortcutsProvider`. Every phrase must include `\(.applicationName)`, because that's an Apple requirement. A phrase like "quiz me on Fixed Income" with no app name will not trigger the shortcut. Use phrases such as these:

- "Quiz me on \(\.$deck) in \(.applicationName)"
- "Study \(\.$deck) in \(.applicationName)"
- "Start my \(.applicationName) review"
- "How many cards are due in \(.applicationName)"
- "Cold call me in \(.applicationName)"
- "Cold call me on \(\.$deck) in \(.applicationName)"

Call `SnapStudyShortcuts.updateAppShortcutParameters()` whenever the deck list changes, so Siri learns the deck names.

Give each shortcut a short title and an SF Symbol so it looks good in the Shortcuts app and in Spotlight.

---

## Part 3. Interactive widget

Extend the existing widget. Read its current code first and keep the current small due-count layout as the fallback when the flag is off.

### Sizes and layouts

- **Small** stays the due count, with a "Start review" link into the app.
- **Medium** shows one due card. The question appears first, with a "Show answer" button. After that tap it shows the answer with two buttons, "Again" and "Got it" (Got it records Good). A small footer reads "14 due · Fixed Income".
- **Large** is the same as medium with all four rating buttons (Again, Hard, Good, Easy) and more room for text.
- **Lock screen (accessoryRectangular)** shows the due count and the next question, and tapping it opens the review.

### Buttons use App Intents

These intents live in a file whose target membership includes both the app and the widget extension. They only touch the App Group snapshot and queue.

- `RevealAnswerIntent(cardId:)` sets `revealedCardId` in the snapshot and reloads timelines.
- `RateWidgetCardIntent(cardId:, rating:)` appends a `PendingRating`, removes that card from `nextDue`, lowers `dueCount` by one, clears `revealedCardId` and reloads timelines.

Use `Button(intent:)` in the widget views. Add `.contentTransition(.numericText())` to the count and a simple transition on the card text, so the change feels animated.

When `nextDue` is empty, show "All caught up" with a checkmark. When the snapshot is missing or older than a day, show "Open SnapStudy to refresh".

### Control Center (optional, C4)

Add a `ControlWidgetButton` labeled "Start Review" that runs `StartReviewIntent` with no deck, so a review is one tap from Control Center or the Action button.

---

## Part 4. Milestones

- **C0.** Labs toggle `siriAndWidgets`, mirrored to App Group defaults together with the Cold Call and Concept Map flags.
- **C1.** `StudySnapshot`, the debounced snapshot writer in `DeckStore`, `PendingRatingQueue` and its tests, plus draining the queue on launch and on foreground.
- **C2.** `DeckEntity` and `DeckQuery`, `StartReviewIntent`, `DueCountIntent`, `AppRouter`, and the App Shortcuts phrases. This milestone is done when the shortcuts appear in the Shortcuts app and Siri starts a review of a named deck on my phone.
- **C3.** The interactive medium and large widgets, the reveal and rating intents, and the lock screen widget. This milestone is done when ratings made from the widget show up in the app's schedule and stats after I open the app.
- **C4.** Spotlight indexing, `ColdCallIntent` and `OpenConceptMapIntent`, the optional Control Center button, and polish.

**Phase C is done when** Siri starts a review of a named deck, the due-count question gets a spoken answer without opening the app, I can rate three cards from the widget and see them in the app afterward, Spotlight finds my decks, every intent behaves gracefully when the flag is off, and turning the flag off leaves the widget looking exactly like it does today.

---

## Part 5. Testing notes and human steps

- App Shortcuts show up in the Shortcuts app automatically, with no setup. If Siri doesn't recognize a phrase right after installing, open the app once and wait a minute. Test phrases in the Shortcuts app first.
- Siri on a real phone is the real test. The Simulator only handles part of it.
- Widgets reload on a budget. During development, use Xcode's widget preview and the "Reload timelines" debug option. On the phone, the reload after each button tap is reliable because it runs from an intent.
- App Intents and App Shortcuts don't need the Siri capability or any special entitlement.
- If the App Group identifier needs to be added to the widget extension's target, tell me where to click in Signing & Capabilities.
- Before the demo, add the medium widget to the home screen of the demo phone, rate a few cards from it so the flow is fresh, and rehearse the Siri phrase in the room. Use the exact wording, including "in SnapStudy".

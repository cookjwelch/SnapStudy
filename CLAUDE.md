# SnapStudy

SnapStudy is an iPhone app for students. You scan class slides, handouts or handwritten notes with the camera. The app reads the text on device, uses AI to turn it into flashcards, and then schedules reviews with a spaced-repetition algorithm so you study each card right before you would forget it.

This is my final project for BZAN 8165 (SwiftUI app development) at Boston College. The course is about building apps with AI assistance, so you are my pair programmer. I need to present this app live and explain how it works, so keep the code readable and explain your changes in plain language.

## Grading goal

There is no rubric checklist. Grades in the A range go to projects that are clearly more complex and elegant than peer work and that apply techniques the class did not teach. Every top project at last year's showcase had at least one significant self-taught component built into the core of the app. Polish and a demo that works every time matter as much as features. An app that only works some of the time drops below a B.

The techniques in this app that go beyond class:

1. VisionKit document camera, wrapped for SwiftUI with UIViewControllerRepresentable
2. On-device text recognition with the Vision framework
3. Generative AI with structured JSON output through Firebase AI Logic (Gemini)
4. A custom spaced-repetition scheduler (modified SM-2) written by hand, with unit tests

Course techniques it also uses: SwiftUI navigation, sheets, forms, @Observable state, Firebase Auth, Firestore with Codable, PhotosPicker, async/await.

## Tech stack

- Swift and SwiftUI, minimum deployment target iOS 27.2
- Observation framework (@Observable) with stores injected through `.environment`
- Firebase iOS SDK through Swift Package Manager, with the FirebaseAuth, FirebaseFirestore, FirebaseAILogic, FirebaseAppCheck and FirebaseAnalyticsCore products (Core, not FirebaseAnalytics, so the advertising ID framework is never linked)
- Swift Testing for unit tests
- No other third-party packages

## File map

```
SnapStudy/
  App/SnapStudyApp.swift          App entry, Firebase setup, RootView (login gate, starts listeners)
  Models/Models.swift             Deck, Card (with spaced-repetition fields), DraftCard, GeneratedDeck
  Services/Scheduler.swift        Rating enum and the SM-2 scheduler (pure function, no Firebase)
  Services/ReviewStats.swift      Reviews per day for the Stats chart (pure function, no Firebase)
  Services/ReminderPlanner.swift  Plans daily reminders from card due dates (pure function, no Firebase)
  Services/ReminderService.swift  Local notifications: permission, schedule, clear
  Services/TextRecognizer.swift   Page text: built-in PDF text or Vision OCR, plus image prep helper
  Services/PDFPageRenderer.swift  PDFKit: PDF pages to images plus their built-in text (max 20)
  Services/PagePlanner.swift      Picks diagram pages to send to Gemini as images (pure function)
  Services/CardGenerator.swift    Prompt, JSON schema and Gemini call that returns a GeneratedDeck
  Services/AuthService.swift      Email, guest (anonymous) auth state, and guest to account upgrade
  App/BetaConfig.swift            Beta switches: guestModeEnabled, privacy policy URL
  App/GuestFlow.swift             Which screen to show and when the guest banner appears (pure, tested)
  Services/AIClient.swift         The one shared Gemini connection (limited-use App Check tokens)
  Services/AppCheckSetup.swift    App Check: debug provider in debug builds, App Attest with DeviceCheck fallback in release
  Services/UsageLimiter.swift     Daily AI limits per user in users/{uid}/usage/{day} (rules pure, tested)
  Services/AnalyticsService.swift Typed analytics events, once-a-day active_day, opt-out (rules pure, tested)
  Models/CardFlag.swift           FlagReason and the CardFeedback report (Foundation only, tested)
  App/AppFont.swift               Font.app(): Atkinson Hyperlegible for Classic, and Index Card when switched on; scales with Dynamic Type
  Views/EditCardSheet.swift       Edit a card's question and answer from review or Cold Call (schedule untouched)
  Views/FlagCardSheet.swift       Flag a bad card, then edit, delete or keep it
  Views/WelcomeView.swift         First screen: Try it now (guest) or I have an account
  Views/CreateAccountView.swift   Guest to account sheet, plus the home screen guest banner
  Services/DeckStore.swift        Firestore listeners, queries (due cards, stage counts), writes
  Views/LoginView.swift
  Views/DeckListView.swift        Home screen with due banner and deck list, plus ReviewSession
  Views/NewDeckView.swift         Scan or pick pages, OCR, generate, edit drafts, save
  Views/DeckDetailView.swift      Stage stats, study button, card list, delete deck
  Views/StatsView.swift           Swift Charts: cards by stage and reviews per day
  Views/ReminderSettingsView.swift Reminder on/off toggle and time picker (@AppStorage)
  Views/SettingsView.swift        Settings sheet: Appearance, Labs toggles (Concept Map, Siri and Widgets), privacy, delete account
  App/Labs.swift                  LabsKey: @AppStorage keys for the Labs flags (default off)
  App/ThemeChoice.swift           Appearance choice (Index Card, Classic, Heights, always light), light or night, Atkinson toggle key (pure, tested, shared with the widget)
  App/HeightsPalette.swift        Heights colors as hex plus the WCAG contrast check (pure, tested)
  App/IndexCardPalette.swift      Index Card colors (light and night) as hex, the default look (pure, tested)
  App/Theme.swift                 Theme tokens, .indexCard, .classic and .heights values, @Environment(\.theme)
  Views/ThemeComponents.swift     ThemedCard, ThemedHeader, ThemedSectionLabel, rating and primary button styles
  Views/IndexCardComponents.swift RuledCard, SpeechCard (icon tail), DeckCard, HeaderBand, pill and scan buttons, with previews
  Services/RuledLayout.swift      Ruled-line math so answer text sits on the rules (pure, tested)
  Views/IndexCardScreenParts.swift Index Card home band and due card, review card face, Cold Call top bar
  Models/ConceptMap.swift         ConceptNode, ConceptLink, ConceptMap (Phase A)
  Services/ForceLayout.swift      Hand-written force-directed graph layout (pure, tested)
  Services/ConceptMapBuilder.swift Two Gemini passes: concepts per deck, then merges and links
  Services/ConceptGraphCleaner.swift Cleans the AI graph: aliases, merges, link caps (pure, tested)
  Services/ConceptMastery.swift   Mastery per concept and its color level (pure, tested)
  Views/ConceptMapView.swift      Concept Map screen: load, build, error states (Labs)
  Views/ConceptMapCanvas.swift    Obsidian-style graph: Canvas drawing, zoom, pan, tap, drag, filters
  Views/ConceptDetailSheet.swift  Concept sheet: mastery ring, connections, cards, study buttons
  Views/ConceptMapControls.swift  Deck filter chips, legend, accessible weakest-first list view
  Services/ConceptMapQueries.swift Neighbors, clusters, study plan, weakest-first sort (pure, tested)
  Services/DemoData.swift         DEBUG only: 3 MBA demo decks with simulated study history (tested)
  Services/ColdCallPolicy.swift   Cold Call rules: give-ups, one follow-up per card, final rating (tested)
  Services/ColdCallGrader.swift   Gemini call that grades a spoken answer, with professor tones
  Services/SystemSpeechIO.swift   SpeechIO protocol plus Apple speech: speak, listen, live transcript, level
  Views/ColdCallMicControls.swift Level meter and the answer button (tap or Hold to talk)
  Services/NaturalSpeechIO.swift  Gemini text-to-speech voice, on by default (questions prefetched whole, other lines streamed)
  Services/SpeechAudio.swift      Trims noise after the last word and fades clip edges (pure, tested)
  Models/StudySnapshot.swift      Widget snapshot and widget ratings queue (Foundation only, shared with the widget)
  Intents/DeckEntity.swift        Deck as an App Entity (indexed in Spotlight), DeckQuery, and OpenDeckIntent for Spotlight taps
  Intents/StudyIntents.swift      Start Review, Cards Due, Cold Call Me, Open Concept Map intents and the Siri phrases
  Intents/IntentReplies.swift     Deck name matching and what Siri says (pure, tested)
  Intents/AppRouter.swift         Hands a route from an intent to RootView
  Intents/WidgetIntents.swift     Widget buttons: Show answer and rating (shared with the widget, App Group only)
  Services/WidgetSync.swift       Builds the snapshot from decks and cards, writes it, reloads widgets
  Services/ColdCallSession.swift  Cold Call state machine: queue, questions, follow-ups, ratings
  Views/ColdCallView.swift        Cold Call setup, live session screen, verdict chip and summary
Demo/live-scan-slide.pdf          Printable slide to scan live in the demo (made by Demo/make_slide_pdf.swift)
  Views/ConceptMapDebugView.swift DEBUG only: fake 30-node graph to check the layout engine
  Views/ColdCallDebugView.swift   DEBUG only: grade a typed answer to check the grader and follow-ups
  Views/ReviewView.swift          Flip-card review with Again/Hard/Good/Easy and FlashcardView
  Views/HeightsReviewParts.swift  Heights review pieces: header band, progress bar, card face, shimmer, done screen
  Views/DocumentScannerView.swift VisionKit wrapper
SnapStudyWidget/                  Widget extension (never imports Firebase; reads StudySnapshot from the App Group)
  SnapStudyWidget.swift           Cards Due widget: small count, interactive medium and large card, lock screen
  SnapStudyWidgetBundle.swift     Widget entry point
SnapStudyTests/
  SchedulerTests.swift
  ReviewStatsTests.swift
  ReminderPlannerTests.swift
  PagePlannerTests.swift
  ForceLayoutTests.swift
  ConceptGraphCleanerTests.swift
  ConceptMasteryTests.swift
  DemoDataTests.swift
  ConceptMapQueriesTests.swift
  ColdCallPolicyTests.swift
  SpeechAudioTests.swift
  SharedDefaultsTests.swift
  StudySnapshotTests.swift
  IntentRepliesTests.swift
  ThemeTests.swift
  RuledLayoutTests.swift
  GuestFlowTests.swift
  AccountDeletionTests.swift
  UsageLimiterTests.swift
  AnalyticsRulesTests.swift
  CardFlagTests.swift
  ColdCallAccessTests.swift
  QAFixesTests.swift
```

## Data model

Firestore layout:

```
users/{uid}/decks/{deckId}   title, createdAt, sourcePageCount
users/{uid}/cards/{cardId}   deckId, front, back, ease, interval, reps, lapses, dueDate, lastReviewed, flaggedAt?, flagReason?, recentQuestions? (last 3 Cold Call wordings)
users/{uid}/reviews/{reviewId} cardId, deckId, rating, date, source (one per rating, for the Stats chart; source is "coldCall" or missing)
users/{uid}/conceptMaps/current  one ConceptMap document (Labs: Concept Map)
cardFeedback/{id}               top-level flag reports: uid, deckId, cardId, reason, front, back, createdAt, appVersion (create only)
users/{uid}/usage/{yyyy-MM-dd}  deckGenerations, conceptMapBuilds, coldCallGrades (daily AI counters; rules in firestore.rules)
```

The App Group `group.com.cook.SnapStudy` holds what the widget and intents need: the mirrored Labs flags (UserDefaults), and two JSON files in the group folder: `StudySnapshot.json` (due count and next 10 due cards) and `PendingRatings.json` (ratings given on the widget). Files, not UserDefaults, because UserDefaults reaches disk a few seconds late and the widget then redraws one tap behind. The app drains that queue at launch and on foreground, logging each with `source: "widget"`.

Cards are stored flat under the user (not nested under decks) so "due today across all decks" stays a simple query. DeckStore keeps everything in memory with real-time snapshot listeners and filters locally. Data per user is small, so this is fine.

Firestore security rules: the source of truth is `firestore.rules` in the repo (per-user data, create-only `cardFeedback` reports, and capped daily `usage` counters). After changing it, paste it into the Firebase console under Firestore Database > Rules and click Publish. If flagging a card fails with "Missing or insufficient permissions", the published rules are older than this file.

## Scheduler rules

Do not simplify or replace these without asking me. The scheduler is one of the main things I will explain in my presentation.

- Again resets reps to 0, adds a lapse, lowers ease by 0.2, and makes the card due in 10 minutes. In a review session the card also goes to the back of the queue.
- The first success gives 1 day (3 if Easy). The second gives 6 days (3 if Hard, 8 if Easy).
- After that, the next interval is the current interval times a multiplier. Hard is 1.2, Good is ease, Easy is ease times 1.3. The interval always grows by at least one day.
- Ease uses the SM-2 formula `ease + 0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)` with q = 3, 4 or 5, and never drops below 1.3.
- Due dates land at the start of the target day.
- A card is New if it has never been reviewed, Mastered if its interval is 21 days or more, and Learning otherwise.

`Scheduler.review` must stay a pure function with `now` and `calendar` parameters so it stays testable.

## Setup checklist (my steps, already done unless unchecked)

- [x] Create the Xcode project. iOS App named SnapStudy, SwiftUI, Swift Testing, minimum iOS 27.2.
- [x] Delete the generated ContentView.swift and the generated App file, then add the files from this folder.
- [x] In the Firebase console, create a project, add the iOS app with the same bundle ID, and add GoogleService-Info.plist to the Xcode target.
- [x] Enable Authentication with Email/Password.
- [x] Create a Firestore database and paste in the rules above.
- [x] Enable Firebase AI Logic and choose the Gemini Developer API.
- [x] Add the firebase-ios-sdk package (https://github.com/firebase/firebase-ios-sdk) with FirebaseAuth, FirebaseFirestore, FirebaseAILogic and FirebaseAppCheck.
- [x] Add "Privacy - Camera Usage Description" to the target's Info settings. Suggested text is "SnapStudy uses the camera to scan your class notes."
- [x] Add SchedulerTests.swift to the test target.
- [x] App Check: AI Logic setup enforces it. The app uses the App Check debug provider, and each Simulator or iPhone that runs the app needs its debug token registered under Security > App Check > Apps > Manage debug tokens. Deleting and reinstalling the app creates a new token.
- [x] Run on a real iPhone. The document scanner does not work in the Simulator, but photo import does.

## Roadmap

The starter code for week 1 and most of week 2 was written outside Xcode and has never been compiled. The first job is to get it building.

### Week 1: risky parts first
- [x] Get the project compiling. Fix any errors from SDK version differences or Swift 6 concurrency checking without changing behavior.
- [x] Scan a page on device and confirm OCR text appears in the "Text the app read" section.
- [x] Confirm Gemini returns cards that decode. If the model name in CardGenerator is wrong, check the Firebase AI Logic docs for the current Flash model.
- [x] Run SchedulerTests and make sure they all pass.

### Week 2: core loop
- [x] Sign up, sign in and sign out all work.
- [x] Saving a deck writes the deck and its cards. They show up on the home screen in real time.
- [x] A review session updates each card's schedule in Firestore, and due counts update right away.
- [x] Deleting cards and decks works.

### Week 3: polish
- [x] A daily local notification at a time I choose when cards are due (UserNotifications).
- [x] A Stats screen with a Swift Charts chart of cards by stage and reviews per day. Reviews per day needs a small review log (one document per review with cardId, rating and date).
- [x] Better empty, loading and error states everywhere. Make the generating step feel fast, for example by showing the page thumbnails while waiting.
- [x] Consistent visual style with an app icon, accent color and a launch screen.
- [x] Accessibility checks with Dynamic Type and VoiceOver labels on the flashcard and rating buttons.

### Stretch (only if everything above is solid)
- [x] PDF import with fileImporter and PDFKit, using the same pipeline.
- [x] When a page has very little text (a diagram slide), send the image itself to Gemini instead of the OCR text.
- [x] Practice mode that quizzes all cards in a deck without changing their schedules.
- [x] A home screen widget showing cards due. This needs an App Group and shared storage, so it is harder than it looks.

### Demo prep
- [ ] A demo account with two or three decks that have a week of review history, so the scheduling is visible.
- [x] A fresh page ready to scan live in front of the class. (Demo/live-scan-slide.pdf, print it.)
- [ ] A backup screen recording in case the Wi-Fi fails.

## How to work with me

- Work on one roadmap item at a time. Build after every change and fix compiler errors before moving on.
- Keep views small. Pull subviews out once a view body gets long.
- Keep Firebase code in the services. Views talk to DeckStore and AuthService, never to Firestore directly.
- Use async/await, not completion handlers, wherever the SDK allows it.
- Do not add new packages or switch AI providers without asking.
- After each change, tell me in two or three sentences what you changed and why, in words I can repeat in my presentation.
- If something needs a step in the Firebase console or Xcode settings that you cannot do, tell me exactly what to click.
- In comments, docs and UI text, never use em dashes.

## Known gotchas

- The document scanner does not work in the Simulator. On iOS 27.2, VNDocumentCameraViewController.isSupported can still be true there, so DocumentScannerView.isSupported also checks targetEnvironment(simulator) to keep the Scan button disabled. Use photo import to test in the Simulator.
- Starting the microphone in the Simulator deadlocks its audio system and crashes the app, so SystemSpeechIO turns listening off there and Cold Call answers are typed. Test spoken answers on a real iPhone.
- FirebaseApp.configure() has to run before AuthService or DeckStore is created. That is why SnapStudyApp builds them in init().
- Firestore snapshot listeners call back on the main thread, which is why DeckStore uses MainActor.assumeIsolated.
- `@DocumentID` fields are ignored when writing, so saving a Card with setData(from:) does not write an id field.
- In older Firebase SDK versions the AI module was imported as FirebaseAI rather than FirebaseAILogic. Match whatever the installed SDK uses.
- A batch commit does not finish until the server confirms it, so saving can hang while offline. That is fine for the demo, but show a spinner.
- The project is on the Blaze plan, so the Gemini Developer API uses the paid tier with prepaid credits. If every Gemini call fails with 429 "prepayment credits are depleted", top up the credits at https://ai.studio/projects (project snapstudy-e0037). No code change is needed.

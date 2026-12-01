# SnapStudy

**The professor who cold calls you first.**

SnapStudy quizzes you out loud on your own class notes. A professor's voice asks the question, you answer by speaking, and the AI grades what you meant, pushes back when you're vague, and feeds the result into a spaced-repetition schedule so each idea comes back right before you'd forget it.

The questions come from your material. Point the camera at a slide, a handout or handwritten notes, and about five seconds later you have a deck to be cold called on.

Built by Cook Welch for BZAN 8165, Prof. John Gallaugher's SwiftUI course at Boston College's Carroll School of Management, Fall 2026.

<!-- Replace with a real screenshot row: cold call, home, scan, review, widget -->
<p align="center">
  <img src="docs/screenshots/cold-call.png" width="180" alt="Cold Call: the professor's question in a speech bubble on the blue screen">
  <img src="docs/screenshots/home.png" width="180" alt="Home screen with cards due today">
  <img src="docs/screenshots/scan.png" width="180" alt="Scanning a page of slides">
  <img src="docs/screenshots/review.png" width="180" alt="Review screen in the Index Card theme">
  <img src="docs/screenshots/widget.png" width="180" alt="Interactive home screen widget">
</p>

<!-- Replace with the demo video link -->
**Demo video:** [Watch the two-minute walkthrough](DEMO_VIDEO_URL)

---

## Why I built it

Anyone in a case-method classroom knows the feeling of hoping not to get cold called. Most of us prepare by rereading slides, which feels like knowing the material but isn't. The research on memory points the other way: pulling an answer out of your own memory beats rereading, saying it out loud makes it stick, and spacing reviews out beats cramming. All three habits are tedious to set up by hand, so most students skip them.

SnapStudy does the setup for you. The camera and the AI write the questions, a professor's voice asks them, and the scheduler handles the spacing.

---

## What it does

### Cold Call: study out loud
A professor quizzes you out loud. Each question is read in a natural Gemini voice, you answer by speaking, and the AI grades your answer against the card. Vague answers get one follow-up question, and the result feeds straight into your schedule. Pick a Supportive, Socratic or Sassy professor. Hold to talk works in a noisy room, and you can type instead at any time.

- **The AI suggests, the code decides.** Plain Swift rules turn the AI's grade into the final rating: "I don't know" is always Again, a wrong answer is always Again, and an answer that needed a follow-up can't score better than Hard.
- **No giveaways.** A playful professor could slip a clue into a question. Gemini is told the answer it must not hint at, and a small tested check rejects any reworded question that uses a key word from the answer.
- **Fast and never stuck.** Grading takes about a second and a half. **Next** works while the professor is still talking. If Gemini or the voice is slow or over its limit, the app falls back to a saved wording, to rating yourself, or to the iPhone voice, and keeps going.

**Why answer out loud?** Psychologists call it the *production effect*: saying something aloud while you study makes it more memorable than reading it silently. University of Waterloo researchers report that earlier studies showed a consistent 14 to 20 percent advantage for reading aloud, most likely because of distinctiveness. Later, you remember "I said that out loud." Two caveats from the same research shaped how SnapStudy uses it:
- **The boost comes from contrast.** When everything is said aloud, most of the advantage disappears. That's why SnapStudy pairs silent flashcard review with spoken Cold Call sessions instead of making everything spoken.
- **Reading aloud helps memory more than understanding** (a 2024 study). The bigger lever is what Cold Call actually asks for: recalling the answer from memory and saying it. Retrieval practice is one of the strongest study techniques known, and a 2025 review found that answering out loud is especially helpful for demanding material, while answering silently is quicker but less thorough.

**Never the same question twice, by design.** Cold Call doesn't just read your flashcards back to you. At the start of each session, Gemini rewrites every question the way a professor would ask it out loud. Each card remembers the last three ways it was asked, and the rewrite is told not to reuse any of them, so the variety is a rule, not luck. You can't get by on recognizing familiar wording; you have to recall the idea itself. If a wording doesn't land, tap **Ask it another way** (up to twice per card) and the professor asks again in new words. The meaning never changes, the answer is never given away, and your answer is always graded against the original card. If Gemini is slow or unreachable, Cold Call uses the card's most recent natural wording, so a session never stalls.

<!-- Add links to the Waterloo production-effect research, the 2024 reading-aloud study and the 2025 retrieval practice review -->

### Feed it, then review on a schedule
- Scan pages with the iPhone's document camera, import photos and screenshots, or import a PDF of lecture slides.
- Text is read on the device with Apple's Vision framework. PDFs use the text already inside them.
- An AI model turns the text into question and answer cards, which you can edit, delete or regenerate before saving. Pages that are mostly diagrams are sent as images, so charts and figures become cards too.
- A spaced-repetition scheduler picks which cards are due each day. You rate each card Again, Hard, Good or Easy, and the buttons show exactly when you'll see it next.
- Practice mode quizzes a whole deck without touching your schedule.
- Fix a card without leaving a review: edit it, or flag it as wrong, unclear, duplicate or not useful.
- A daily reminder at the time you choose, only on days when cards are due.
- Decks sync across devices in real time through Firebase.
- A stats screen charts cards by stage (new, learning, mastered) and reviews per day.
- Try it as a guest with no sign-up, and keep everything when you create an account.

### Accessibility by design
Accessibility isn't a setting you have to find. It's how the app is built.
- **Readable your way.** One switch in Settings changes the text to Atkinson Hyperlegible, a typeface from the Braille Institute where letters like I, l and 1 can't be confused. The Classic look always uses it.
- **Dynamic Type everywhere.** Text grows with the phone's text size, and layouts restack at the largest sizes.
- **VoiceOver reads what matters.** Flashcards read only the side that's showing, rating buttons say the result ("Good. Next review in 1 day."), deck rows read as one sentence, charts read bar by bar, and the Concept Map has a list view that works without seeing the graph.
- **Study without a screen.** Cold Call reads each question aloud and grades a spoken answer. VoiceOver focus follows the session, and the microphone only listens after a double tap, so VoiceOver's own voice is never recorded. "Hey Siri, cold call me in SnapStudy" works for VoiceOver users without any setup.
- **Respects system settings.** Reduce Motion turns the card flip into a fade, and every theme color passes a 4.5:1 contrast check in the unit tests.

### Labs (experimental, switched on in Settings)
- **Siri and Widgets.** Ask Siri "Quiz me on Fixed Income in SnapStudy" to open a review of that deck, or "How many cards are due in SnapStudy" for an answer without opening the app. The medium and large widgets let you reveal and rate a due card from the home screen. Decks show up in Spotlight, and the main actions are in the Shortcuts app. (The plain cards-due widget works without this switch.)
- **Concept Map.** Reads every deck, finds the core ideas and how they connect, including links between different courses, and draws them as an interactive graph colored by how well you know each one. Tap a weak concept to study just those cards.

### Themes
- **Index Card**, the default, matches the app icon: white index cards with a red line and light blue rules, on bright blue. The ruled lines are drawn in code, and the answer text sits on them like handwriting.
- Or choose **Classic**, the original look, or **Heights**, a maroon, gold and ivory look with a serif display face. Index Card and Heights both have a matching dark mode, and the widget follows your choice.

---

## Why not just use ChatGPT?

You can paste a slide into a chatbot and get flashcards. That works once. Studying isn't a one-time answer; it's a habit over weeks. SnapStudy does the parts a chat window can't: it remembers every card and schedules it for the moment you're about to forget, it needs no prompting, it comes to you through reminders, the widget and Siri, and Cold Call turns studying into spoken, graded retrieval practice whose results feed that schedule. The AI is used where it's strong (reading messy slides, writing and rewording questions, judging meaning), and plain, tested code makes the decisions that need to be trusted.

---

## How it works

```mermaid
flowchart LR
    A[Camera, photos<br/>or PDF] --> B[Vision OCR<br/>on device]
    B --> C[Gemini via<br/>Firebase AI Logic]
    C --> D[Draft cards<br/>you edit]
    D --> E[(Firestore)]
    E --> F[Cold Call<br/>or review]
    F --> G[Scheduler]
    G --> E
    E --> H[Widget, Siri,<br/>Spotlight]
```

1. **Capture.** VisionKit's document camera finds the page edges and fixes perspective. The Vision framework reads the text on the device.
2. **Generate.** The text goes to Gemini through Firebase AI Logic with a fixed JSON schema, so every response decodes straight into Swift types. The prompt asks for one idea per card, about one card per page, answers of 25 words or fewer, and nothing that isn't in the source material. Gemini's fast model writes a deck in about five seconds, with the bigger model as a backup. If a lecture is longer than the app can read at once, it says how much it covered.
3. **Cold Call or review.** Gemini rewords each question so it's never asked the same way twice and grades spoken answers. The scheduler updates each card's interval and ease after every rating, spoken or tapped.
4. **Sync.** Firestore listeners keep every device and screen up to date. The widget reads a small shared snapshot and queues its ratings for the app to apply, so it never touches the network.

---

## The algorithms behind it

The course is about building apps with AI as a pair programmer, and this codebase was written that way. Three pieces are original logic rather than framework glue. Each is kept as plain Swift with no UI or Firebase code, and each is covered by unit tests.

### 1. The spaced-repetition scheduler (`Scheduler.swift`)
A modified version of SM-2, the algorithm behind SuperMemo and Anki.
- Again resets the streak, lowers the card's ease and brings it back in ten minutes.
- The first two successes schedule 1 day and then 6 days, adjusted for Hard and Easy.
- After that, each interval is the previous one times a multiplier: 1.2 for Hard, the card's ease for Good, and ease times 1.3 for Easy.
- Ease follows the SM-2 formula and never drops below 1.3, so hard cards don't disappear forever.
- A card counts as mastered once you can go three weeks without seeing it.

### 2. The force-directed layout (`ForceLayout.swift`)
The concept map is laid out with a Fruchterman-Reingold simulation written from scratch. Every node pushes every other node away, linked nodes pull together, and a weak gravity keeps clusters on screen. A cooling temperature lets the map settle, and a collision pass stops nodes from overlapping. Starting positions are seeded from a stable hash of each concept's name, so the map looks the same every time you open it.

### 3. The cold-call grading policy (`ColdCallPolicy.swift`)
The AI grades spoken answers, but the rules that turn a grade into a rating are deterministic. An empty answer or "I don't know" skips the AI call entirely. Each card gets at most one follow-up. A wrong answer is always Again, and an answer that needed a follow-up can't score better than Hard, whatever the model says. The same file decides which past wordings each card remembers and checks every reworded question against the card's answer, so a question never gives the answer away.

---

## Tech stack

- Swift and SwiftUI, iOS 27.2 and later, with Observation for app state
- VisionKit, Vision and PDFKit for scanning, on-device text recognition and PDF import
- Firebase Authentication (email and guest), Cloud Firestore, Firebase AI Logic (Gemini), App Check and Analytics (no advertising ID)
- Speech and AVFoundation for Cold Call
- App Intents and WidgetKit for Siri, Shortcuts, Spotlight and the widgets
- Swift Charts for stats
- Swift Testing for unit tests
- Atkinson Hyperlegible and Playfair Display, both under the SIL Open Font License

---

## Running it yourself

### Requirements
- Xcode 27 or later
- An iPhone running iOS 27.2 or later. The document scanner and the microphone don't work in the Simulator, but photo import and typed Cold Call answers do.
- A Firebase project on the Blaze plan (the app uses the paid Gemini tier)

### Setup
1. Clone the repo and open `SnapStudy.xcodeproj`.
2. In the [Firebase console](https://console.firebase.google.com), create a project and add an iOS app with your own bundle ID.
3. Download `GoogleService-Info.plist` and add it to the SnapStudy target. It's listed in `.gitignore`, so it isn't committed.
4. Enable **Authentication** with the Email/Password and Anonymous providers.
5. Create a **Firestore** database and publish the rules in [`firestore.rules`](firestore.rules).
6. Enable **Firebase AI Logic** and choose the Gemini Developer API.
7. AI Logic enforces **App Check**. Run the app once from Xcode, copy the debug token it prints in the console, and add it under App Check, Apps, Manage debug tokens.
8. In Xcode, set your own team and bundle ID under Signing and Capabilities, and update the App Group identifier on both the app and widget targets to match.
9. Build and run on your iPhone.

### Running the tests
Press Cmd-U in Xcode, or run:

```bash
xcodebuild test -scheme SnapStudy -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

---

## Project structure

```
SnapStudy/          App source: views, services, models, theme, all in one folder
  Intents/          App Intents and Siri phrases
SnapStudyWidget/    Widget extension
SnapStudyTests/     Unit tests for the scheduler, layout, grading policy, queues and more
Demo/               A printable slide for live scanning
firestore.rules     Firestore security rules
```

`CLAUDE.md` has a file-by-file map. The specs I wrote for each phase of the build and handed to my AI pair programmer are in the root: `MOONSHOTS.md` (Concept Map and Cold Call, which started in Labs), `SIRI_WIDGETS.md`, `HEIGHTS_THEME.md` and `BETA.md`. They're a fair record of how the app was planned, milestone by milestone.

---

## Privacy

- Text is read on the device. Only pages that are mostly diagrams are sent to the AI as images, and SnapStudy doesn't store them.
- The recognized text is sent to Google's Gemini model through Firebase to write the cards.
- Decks, cards and review history are stored in Firestore under your account, and only you can read them.
- Anonymous usage counts (like decks made and reviews finished) never include your cards, deck names or email, and you can turn them off in Settings.
- Delete your account and everything in it from Settings at any time.
- Read the full [privacy policy](https://gist.github.com/cookjwelch/24c7ecb1872c068f5a961cda6f5db09c).

---

## What's next

- Cold call prep for case-method programs, MBA first and then law: upload tomorrow's case and get cold called on it tonight
- A TestFlight beta with classmates
- Shared class decks: one person scans Tuesday's slides and the whole section gets the deck from a link
- A memory model fitted to your own review history, with an exam-readiness forecast

---

## Acknowledgments

- Prof. John Gallaugher and the BZAN 8165 teaching team. The course is [free online](https://bit.ly/prof-g-swiftui).
- Piotr Woźniak's SM-2 algorithm, the basis of the scheduler
- Fruchterman and Reingold's 1991 force-directed graph drawing paper, the basis of the layout engine
- The Braille Institute, for Atkinson Hyperlegible, and Claire Coullon, for Playfair Display
- Built with Claude as an AI pair programmer, in keeping with the course's approach

## License

<!-- Pick one: MIT if you want others to reuse the code, or "All rights reserved" if you might commercialize it -->
Copyright 2026 Cook Welch. All rights reserved.

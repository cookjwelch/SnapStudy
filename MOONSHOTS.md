# SnapStudy Moonshots

Read CLAUDE.md first for the project overview. This file covers two new features that go on top of the finished app, built in this order.

1. **Phase A, Concept Map.** AI finds the key concepts across all my decks and how they connect, including connections between different courses. The app draws them as an interactive graph colored by mastery. Tapping a concept lets me study exactly those cards.
2. **Phase B, Cold Call mode.** A voice tutor quizzes me out loud, pushes back on vague answers, and turns each exchange into a rating for the existing scheduler.

The app works today, and everything here exists to make the final demo more impressive without putting the working version at risk. Those two goals decide every tradeoff. If a choice makes the moonshot fancier but the app less reliable, pick reliable.

---

## Part 0. Ground rules (read before every session)

### Rule 1. Work on a separate git branch

- Before changing anything, confirm the current branch. Phase A happens on `moonshot/concept-map` and Phase B happens on `moonshot/cold-call`. If we are on `main`, stop and tell me.
- Never commit to `main`, merge into `main`, rebase, or delete branches or tags. I do merges myself after testing.
- The tag `demo-safe-1` marks the last fully working version. Never move or delete it.
- If you can run git, commit after each milestone below with a short message like `A2: concept extraction pass`. If you can't run git, end each milestone by telling me "Checkpoint, commit now" with a suggested commit message.

### Rule 2. Put each feature behind a settings toggle

- Add a Labs section to Settings with one toggle per feature. Phase A adds "Concept Map". Phase B adds "Cold Call" and, later, a nested "Natural voice (experimental)".
- Store the toggles with `@AppStorage`, using the keys in the Labs file below. They default to off.
- Off means fully off. No entry points are visible, no AI calls run, no listeners attach and no background work happens. The rest of the app behaves exactly like the `demo-safe-1` version.
- If a toggle is switched off while its screen is open, close that screen gracefully and keep any work already saved.
- Any error in a moonshot feature shows an error state inside that feature. It must never crash the app or block the core flows (scanning, generating, reviewing).

### Rule 3. Keep the data backward compatible

`main` and the moonshot branches talk to the same Firebase project and the same account. Old code has to keep working with data the new code writes.

- Only add new Firestore collections or new optional fields.
- Never rename, remove or change the type of an existing field on `Deck`, `Card` or the review log.
- New data lives under `users/{uid}/...`, so the existing security rules already cover it.

### Rule 4. How we work

- Do one milestone at a time. Before starting a milestone, give me a short plan (files to add or change, in a few lines) and wait for my OK.
- Build after every change and fix compiler errors before moving on.
- Keep pure logic (layout math, graph cleanup, grading policy) in plain Swift types with no SwiftUI or Firebase imports, so it can be unit tested.
- After each milestone, explain what you built in two or three plain sentences I could say in my presentation.
- If something needs a step in Xcode settings, the Firebase console or the iPhone's Settings app, tell me exactly what to click.
- Never use em dashes in comments, docs or UI text.

---

## Part 1. Labs toggles (do this first, as milestone A0)

Create `Labs.swift`:

```swift
enum LabsKey {
    static let conceptMap = "labs.conceptMap"
    static let coldCall = "labs.coldCall"
    static let coldCallNaturalVoice = "labs.coldCall.naturalVoice"
    static let coldCallUpdatesSchedule = "labs.coldCall.updatesSchedule"
}
```

- If the app already has a Settings screen, add a "Labs" section to it. If not, create one and open it from the home screen's account menu.
- Each toggle gets a one-line description, such as "Concept Map: see how ideas connect across your decks." Write descriptions as plain sentences in the UI.
- Entry points read the flag with `@AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false`.

**A0 is done when** the toggles appear in Settings, survive an app relaunch, and turning one on or off has no other effect yet.

---

## Part 2. Phase A, Concept Map

### What I will demo

I open the map and the nodes animate into place. Concepts from my three courses form clusters, and a few highlighted links cross between courses. I tap a red node, see its connections and cards, and tap "Study these 5 cards."

### Data model

Add `ConceptMap.swift` in Models.

```swift
struct ConceptNode: Codable, Hashable, Identifiable {
    var id: String            // local id like "k12", stable within one map
    var name: String          // 1 to 4 words
    var summary: String       // one sentence
    var cardIds: [String]     // Firestore card ids
    var deckIds: [String]     // decks those cards come from
}

struct ConceptLink: Codable, Hashable {
    var from: String          // ConceptNode.id
    var to: String
    var label: String         // short verb phrase, read from -> to
}

struct ConceptMap: Codable {
    var builtAt: Date
    var cardCountAtBuild: Int
    var deckIdsAtBuild: [String]
    var nodes: [ConceptNode]
    var links: [ConceptLink]
}
```

The map is stored as one document at `users/{uid}/conceptMaps/current`. A map of about 120 concepts is well under Firestore's 1 MB document limit.

A link is cross-course when the two nodes share no deck ids. Compute that on the fly. Don't store it.

### Mastery per concept

- Each card gets a mastery score of 0 when it has never been reviewed. Otherwise the score is `min(1, Double(interval) / 21)`, which lines up with the existing Mastered stage at 21 days.
- A concept's mastery is the average over its cards. If every card is new, mastery is nil and the node is gray.
- Colors are red below 0.34, orange below 0.67 and green otherwise, plus gray for nil. Mastery is computed live from `DeckStore.cards`, so the colors update as I review, with no need to rebuild the map.

### Building the map (two AI passes)

Put this in `ConceptMapBuilder.swift` in Services. It uses the same Firebase AI Logic structured-output pattern as `CardGenerator`.

The map needs at least 2 decks and 10 cards. Below that, the screen shows an empty state that explains why.

**Pass 1 runs per deck and extracts concepts.** Give the model the deck title and its cards as `c1: front / back` lines. Use short local aliases (c1, c2, ...) in place of Firestore ids to save tokens, then map them back afterward. Run decks concurrently, at most 3 at a time, to stay under rate limits.

Schema:
```swift
Schema.object(properties: [
    "concepts": .array(items: .object(properties: [
        "name": .string(),
        "summary": .string(),
        "cardIds": .array(items: .string())
    ]))
])
```

Prompt:
```
These flashcards come from one course deck titled "<deck title>".
Identify the 4 to 10 core concepts the deck teaches.
- "name" is 1 to 4 words in Title Case.
- "summary" is one sentence of 20 words or fewer.
- "cardIds" lists the ids of every card that tests this concept. A card may belong to more than one concept. Use only ids from the list below.
- Prefer concepts a student would study as a unit, not single facts.

Cards:
<c1: front / back>
...
```

After Pass 1, give each concept a local id (k1, k2, ...), map card aliases back to Firestore ids, drop unknown ids, and drop concepts left with no cards.

**Pass 2 runs once, merging duplicates and proposing links.** Give the model only the concept list (`k1 | name | deck title | summary`), not the cards.

Schema:
```swift
Schema.object(properties: [
    "merges": .array(items: .object(properties: [
        "into": .string(),
        "from": .array(items: .string())
    ])),
    "links": .array(items: .object(properties: [
        "from": .string(),
        "to": .string(),
        "label": .string()
    ]))
])
```

Prompt:
```
These concepts come from several course decks of one MBA student.
1. Merge concepts that are the same idea, within a deck or across decks. Keep the clearest one as "into".
2. Propose links between related concepts. Use meaningful relationships such as "is a type of", "is used to calculate", "depends on", "contrasts with", "drives", "is measured by".
3. Links between concepts from DIFFERENT decks are the most valuable. Include every genuine one, but never invent a weak connection.
- Each concept should have 1 to 5 links.
- "label" is a 2 to 5 word verb phrase that reads from "from" to "to".
- Use only the ids listed.

Concepts:
<k1 | name | deck | summary>
...
```

**Cleanup is pure Swift.** Put it in `ConceptGraphCleaner` and unit test it.

1. Apply merges. The `into` node keeps its name and summary, takes the union of cardIds and deckIds, and every id in `from` is remapped to `into`. Ignore merges that point at unknown ids or chain in a loop.
2. Remap link endpoints through the merge map, then drop self-links, links to unknown ids and duplicates. Treat A to B and B to A as duplicates and keep the first.
3. Cap each node at 6 links and the whole map at 200 links, keeping cross-course links first.
4. Cap the map at 120 nodes, dropping the nodes with the fewest cards.

### Build UX

- The first visit shows a "Build my map" button. Progress shows "Reading 4 decks…", then "Connecting ideas…".
- Save the result to Firestore and load it on later visits with no AI call.
- If the card count or deck list changed since `builtAt`, show a banner: "You've added new cards since this map was built." with a Rebuild button. Never rebuild automatically.
- A failure in either pass shows a retry state and keeps the previous map if there is one.

### Layout engine (hand-written, a key talking point)

Put this in `ForceLayout.swift`. It's a pure value type with no SwiftUI. Use a Fruchterman-Reingold force-directed layout.

```swift
struct ForceLayout {
    struct Node { var id: String; var position: CGPoint; var radius: CGFloat; var pinned = false }
    var nodes: [Node]
    var edges: [(Int, Int)]
    var size: CGSize
    var temperature: CGFloat
    var isSettled: Bool { temperature < 0.5 }
    mutating func step(iterations: Int = 1)
}
```

- `k = sqrt(area / nodeCount) * 0.8`.
- Repulsion between every pair of nodes is `k² / distance`. Attraction along each edge is `distance² / k`. A weak gravity of about `0.05 * k` pulls every node toward the center so clusters don't drift off screen.
- Each iteration moves a node by at most `temperature`. Temperature starts at `size.width / 10` and is multiplied by 0.95 each iteration.
- After the force step, run a collision pass that pushes overlapping circles apart so they're separated by their radii plus 8 points.
- Clamp distances to a minimum of 0.01 and skip pinned nodes.
- Starting positions must be deterministic, so the map looks the same every time I open it. Seed a small random number generator such as SplitMix64 from a stable hash of the concept name (FNV-1a over its UTF-8 bytes). Do not use Swift's `hashValue`, because it changes on every launch.
- Node radius is `14 + 3 * sqrt(cardCount)`, capped at 34.

Tests for `ForceLayout`:
- After it settles, no two nodes overlap.
- After it settles, connected nodes are on average closer together than unconnected ones.
- Every position stays finite and inside the bounds.
- The same input gives the same output across two runs.

### Decisions made while building (these override the numbers above)

Tuned during A1 and A3. Keep these unless I say otherwise.

- **Layout forces.** The center pull is `0.6 * distance` (the `0.05 * k` above let nodes pile up against the edges). Nodes only repel each other within `2k`, the grid variant from the original Fruchterman-Reingold paper.
- **Layout area.** The layout runs in its own area of about 100 by 100 points per concept, 1.4 times taller than wide to suit a portrait phone. The screen zooms to fit the dots plus room for labels, and that fit is frozen once the layout settles so dragging a dot never moves the view.
- **Obsidian look.** Dots are colored by mastery in soft tones (55% strength, the selected dot at full strength; gray when unstudied), and dot size follows the number of connections, not cards: `4 + 2 * links`, capped at 16, so a six-link hub is almost three times the size of a one-link concept. Links are thin and light, with cross-course links dashed in the accent color.
- **Labels.** Labels fade in as the dots spread apart on screen (pinch to see more). They are placed most connected first, and a label is skipped if it would overlap another label or any dot. Long names end in an ellipsis after 17 characters. The selected concept and its neighbors always get labels.
- **Touch.** Taps, dot drags and panning share one drag gesture so a tap selects instantly. Double tap to reset runs alongside it.
- **Merges stay within a deck.** Pass 2 merges duplicates only inside the same deck. When two courses cover the same idea, Pass 2 links them instead, and `ConceptGraphCleaner` turns any cross-deck merge it still receives into an "is the same idea as" link. (Merging across decks was erasing the cross-course links the demo depends on.)
- **Optional for A5.** While dragging a dot, briefly let the layout move again so connected dots follow (Obsidian's live feel). Drop it if it misbehaves.

### Map screen

Add `ConceptMapView.swift`. When the flag is on, it opens from a "Map" button in the home screen toolbar.

- Draw edges and nodes in a SwiftUI `Canvas`. Cross-course edges are dashed in the accent color. All other edges are thin gray lines.
- Settle the layout with a visible animation. A `TimelineView(.animation)` advances the layout a few iterations per frame until `isSettled`. With Reduce Motion on, settle instantly.
- Pinch zooms from 0.5x to 3x, dragging the background pans, and double-tapping the background resets the view.
- Dragging a node moves it and pins it there.
- Labels show for every node at zoom 0.9 and above. At lower zoom, only the selected node and its neighbors get labels. Truncate labels to 18 characters.
- Tapping a node selects it, highlights it and its neighbors, and dims everything else. A sheet slides up with the name, summary and mastery ring, each connected concept with its link label (tappable to jump to it), the list of cards, and the buttons below.
  - "Study these N cards" starts a `ReviewSession` with that concept's due cards. If none are due, it uses the app's existing practice mode and says so.
  - "Study this cluster" covers the concept plus its direct neighbors.
  - "Cold call me on this" appears only once Phase B exists and its flag is on.
- Deck filter chips appear at the top. A "Cross-course only" toggle dims every link except cross-course ones.
- A small legend explains the mastery colors and the dashed cross-course links.
- A "List" toggle switches to an accessible list view sorted from weakest mastery to strongest. It works with VoiceOver and is also a demo fallback if the canvas misbehaves.

### Phase A milestones

- **A0.** Labs toggles are in place.
- **A1.** `ConceptMap` models, `ForceLayout` and its tests are done. A debug screen can draw a hard-coded fake graph of about 30 nodes.
- **A2.** Pass 1 and Pass 2 work, `ConceptGraphCleaner` and its tests are done, and the map saves to and loads from Firestore.
- **A3.** The real map screen works with Canvas drawing, the settling animation, zoom, pan and tapping a node.
- **A4.** The concept sheet, studying a concept or cluster, filters, cross-course highlighting and the list view all work.
- **A5.** Polish is done: empty, error and stale states, the legend, Dynamic Type in the sheet and list, and performance with 120 nodes on my phone.

**Phase A is done when** all tests pass, the map builds from my real decks in under about 30 seconds, it settles smoothly, at least a few cross-course links show up, studying from a concept updates the scheduler, and turning the toggle off makes the app behave exactly like `demo-safe-1`.

---

## Part 3. Phase B, Cold Call mode

Start only after I've merged Phase A into `main`, tagged it `demo-safe-2` and created the `moonshot/cold-call` branch.

### What I will demo

I tap "Cold call me on this" on a red concept. The app asks a question out loud like a professor. I give a vague answer on purpose, and it pushes back with a follow-up. I answer properly, and it says something like "Good. That one comes back in 6 days." The summary screen shows each question, what I said, the verdict and the new schedule.

### Architecture

Build the turn-based engine first. It is the version that ships. A natural-voice engine is an optional experiment at the end (B5).

- `ColdCallSession` is a `@MainActor @Observable` class that owns the queue, the state machine and the transcripts, and calls everything else.
- `SpeechIO` is a protocol for the voice layer, with `speak(_ text: String) async`, `listen(hints: [String]) async throws -> String` and a published live transcript plus audio level. The turn-based implementation is `SystemSpeechIO`.
- `ColdCallGrader` is the AI call that grades an answer.
- `ColdCallPolicy` is a pure struct with the rules that turn grades into ratings. Unit test it.

State machine:
```
idle -> preparing -> asking -> listening -> grading -> feedback
     -> (followUpAsking -> listening -> grading -> feedback) at most once per card
     -> next card ... -> summary
```

### Speech in and out

Put this in `SystemSpeechIO.swift`.

- **Listening** uses `SFSpeechRecognizer` (en-US) with `AVAudioEngine` and an `SFSpeechAudioBufferRecognitionRequest`. Turn on partial results, `addsPunctuation`, and `requiresOnDeviceRecognition` when `supportsOnDeviceRecognition` is true.
- Set `contextualStrings` to key terms taken from the card's answer and the concept name. This helps recognition with jargon like "duration" or "convexity".
- The answer ends in one of three ways. I tap a big "I'm done" button, 2 seconds of silence pass after at least a few words, or a hard cap of 45 seconds is reached.
- Add a "Hold to talk" option in the session setup. In that mode the app only listens while the button is held. It's the safer mode for a noisy classroom.
- Show the live transcript on screen as I speak, plus a simple level meter from the buffer's RMS. The audience should see the words appear.
- **Speaking** uses `AVSpeechSynthesizer`. Keep one instance alive for the whole session, because a deallocated synthesizer stops mid-sentence. Wait for each utterance to finish through the delegate with a continuation.
- Prefer a premium or enhanced en-US voice if one is installed, and fall back to the default otherwise.
- Never listen while the app is speaking, so it doesn't transcribe itself.
- Use the `.playAndRecord` audio session with `.defaultToSpeaker`, and restore the previous session when the cold call ends.
- Always show the spoken question as text on screen too.

### Preparing the session

- Session setup offers a source (a deck, a concept or a cluster from the map), a length of 5, 8 or 10 cards, a tone (Supportive, Socratic or Tough Professor) and Hold to talk on or off.
- The queue takes due cards first, then the cards with the lowest mastery, with no duplicates.
- Make one batched AI call at the start to rewrite the queue's card fronts as spoken questions. If it fails, fall back to the raw card fronts.

Rewrite prompt:
```
Rewrite each flashcard prompt as a question a business school professor would ask out loud during a cold call. Tone: <tone>.
- Keep the meaning identical and do not reveal the answer.
- 25 words or fewer.
- Say symbols and formulas in words (for example "the change in price over the change in yield").
Return the same ids.
```
Schema: `{ "questions": [ { "id": string, "spoken": string } ] }`

### Grading

Put this in `ColdCallGrader.swift`. It uses the same structured-output pattern. Use the app's existing model name, and if a grade regularly takes longer than about 3 seconds, try a Flash-Lite model for grading only.

Schema:
```swift
Schema.object(properties: [
    "verdict": .enumeration(values: ["correct", "partial", "incorrect", "vague"]),
    "rating": .enumeration(values: ["again", "hard", "good", "easy"]),
    "feedback": .string(),
    "followUp": .string()
])
```

Prompt:
```
You are a <tone> business school professor running a cold call. Grade the student's spoken answer against the reference answer.
Question asked: <spoken question>
Reference answer: <card back>
Student's answer (speech transcript, may contain recognition errors): <transcript>
<if this is a follow-up: "Your earlier follow-up was: <followUp>. Their first answer was: <first transcript>.">

- verdict: "correct" if the key idea is there, even in different words. "partial" if part of it is there. "vague" if they talk around it without committing to the idea. "incorrect" if it is wrong or missing.
- rating: "easy" only for a crisp, complete, confident answer. "good" for correct. "hard" for partial or correct only after a follow-up. "again" for incorrect.
- feedback: one or two spoken sentences, 30 words or fewer, in your tone. When the answer was not correct, include the key idea.
- followUp: one probing question if the verdict is "partial" or "vague" AND no follow-up has been asked yet for this card. Otherwise an empty string.
Ignore filler words and small transcription errors.
```

`ColdCallPolicy` rules (pure, tested):
- An empty transcript, or one matching "I don't know", "no idea", "pass" or "skip", skips the AI call. The rating is again, and the feedback just reads the reference answer.
- At most one follow-up per card. If the model asks for a second one, ignore it.
- A verdict of incorrect always becomes again, whatever rating the model returned.
- A card that needed a follow-up can be rated hard at best.
- A verdict of partial with a rating of good or easy is lowered to hard.

### Scheduler integration

- When `LabsKey.coldCallUpdatesSchedule` is on (it defaults on), record each final rating with the same `DeckStore` method that review sessions use, and write a review log entry with a new optional field `source: "coldCall"`.
- When it's off, the cold call is practice only and nothing is saved.
- The feedback ends with the next interval, using the existing `Scheduler.previewLabel` ("That one comes back in 6 days").

### Session screen and summary

Put this in `ColdCallView.swift`.

- Show the question large, the live transcript under it, the level meter while listening, a "thinking" state while grading, and then a verdict chip (green, orange or red) with the feedback text.
- Progress dots run across the top. An End button stops at any time and keeps the ratings already given.
- The summary lists, for each card, the question, my transcript, the verdict, the rating and the next due date, with a total like "6 of 8 correct" at the top.
- Entry points, when the flag is on, are a "Cold Call" button on the deck detail screen and the "Cold call me on this" button in the concept map sheet.

### Failures never end the session badly

- If microphone or speech permission is denied, switch to typing the answer, and grade the typed text the same way.
- If speech recognition errors out, retry once, then switch to typing for that card.
- If grading fails because of the network or the AI, show the four manual rating buttons for that card and continue.
- If speaking fails, show the text and continue.
- Turning the flag off mid-session ends the session and keeps the ratings already given.

### Human setup steps (tell me when we reach them)

- Add "Privacy - Microphone Usage Description" with the text "SnapStudy listens to your spoken answers in Cold Call mode."
- Add "Privacy - Speech Recognition Usage Description" with the text "SnapStudy turns your spoken answers into text so they can be graded."
- On my iPhone, download an Enhanced or Premium English voice in Settings > Accessibility > Spoken Content (it may be called Read & Speak) > Voices.

### B5 (optional and experimental). Natural voice with the Gemini Live API

Do this only if B1 to B4 are solid and at least 4 days remain before the code freeze. It lives behind the nested toggle `LabsKey.coldCallNaturalVoice`, and the turn-based engine stays the default.

- Firebase AI Logic includes the Gemini Live API for real-time two-way audio. The Swift pieces are `FirebaseAI.firebaseAI(backend: .googleAI()).liveModel(modelName:generationConfig:)`, `LiveGenerationConfig(responseModalities: [.audio])`, `connect()`, `sendAudioRealtime`, `sendTextRealtime`, `session.responses` and `close()`.
- Audio goes in as 16-bit PCM at 16 kHz and comes out as 16-bit PCM at 24 kHz.
- Check the installed SDK's source for the exact current API and for transcription options. Live model names change often, so I'll look up the current one on the Firebase Models page.
- Tool calling for the Live API isn't documented yet, so don't depend on it. The app stays in charge of the flow. For each card, the app sends the question and the reference answer as a text instruction. The Live model handles the spoken back-and-forth. Input transcription captures what I said, and the same `ColdCallGrader` and `ColdCallPolicy` decide the rating.
- Decision made while building: the Live API was dropped for speaking. Handed a question as text, the Live conversation model answered it instead of reading it. The natural voice now uses the stable text-to-speech model `gemini-3.8-flash-tts` (voice "Charon"), which reads each line word for word. Listening stays with Apple's on-device recognizer, which keeps the live transcript, silence detection and Hold to talk. Any failure falls back to the iPhone voice. The end-of-line static turned out to be a fixed 0.16 s burst Gemini appends to every whole (non-streamed) clip; SpeechAudio cuts it. Questions are prefetched as whole clips so they start instantly; feedback and follow-ups are streamed so they start about 1 s after grading.
- The exit rule is strict. If it isn't reliable after one focused day of work, drop it. The turn-based version is the one that ships.

### Phase B milestones

- **B1.** `ColdCallPolicy` and its tests, plus `ColdCallGrader` running against typed answers on a simple debug screen.
- **B2.** `SystemSpeechIO` for speaking and listening, with the live transcript and level meter, Hold to talk, and the permission and typing fallbacks.
- **B3.** The full `ColdCallSession` state machine, question rewriting, follow-ups, scheduler and review log integration, and the summary screen.
- **B4.** Entry points from deck detail and the concept map sheet, tone options, polish, and a run through every failure case.
- **B5.** Optional natural voice.

**Phase B is done when** a full 8-card session runs hands-free on my phone in a normal room, vague answers reliably get a follow-up, ratings show up in the scheduler and stats, every failure case falls back without crashing, and turning the toggle off makes the app behave like `demo-safe-2`.

---

## Part 4. Demo prep and code freeze

- Use a separate demo account with decks from three courses, so the map has real cross-course links.
- Give it a few weeks of review history so the mastery colors aren't all gray. If the app has a debug seeding tool, use it. If not, add a debug-only one behind `#if DEBUG` that writes simulated review history to the demo account.
- Rehearse the demo with both toggles on and again with both off. Both versions should work.
- Record a backup screen recording of the full demo.
- Three days before the presentation, the code freezes. After that only bug fixes go in. The final version gets merged to `main` and tagged `demo-final`.

### Two-to-three-minute demo outline

1. One sentence on the problem. "Studying from slides is passive. SnapStudy turns them into a study plan."
2. A quick scan of a page, with cards generated live (15 seconds).
3. Open the Concept Map and let it settle. Point out a cross-course link.
4. Tap a red concept, then "Cold call me on this." Give one vague answer to show the follow-up, then a good one.
5. The summary screen and the updated schedule. Close with what's custom built: the scheduler, the layout engine and the cold-call policy.

# SnapStudy presentation cheat sheet

**Open with:** "Every one of us has sat in a case discussion hoping not to get cold called. SnapStudy is the professor who cold calls you first, out loud, on your own notes, the night before. It grades what you meant, pushes back when you're vague, and remembers which ideas you're about to forget."

**The story in three beats:**
1. **The problem.** Rereading slides feels like knowing them, but it isn't. What works is pulling the answer out of your own memory, out loud, and doing it again right before you'd forget.
2. **The product.** Cold Call: a professor quizzes you by voice on your own material, follows up when you're vague, and feeds every answer into a spaced-repetition schedule.
3. **The engine.** Point your camera at a page and the questions exist about 5 seconds later. A scheduler I wrote by hand decides what comes back and when.

## Demo order (about 6 minutes)

1. **Lead with Cold Call (about 90 seconds).** Pick **Sassy**, start on a deck, and answer one question **vaguely on purpose**. Let the professor push back with a follow-up, then answer properly. Point at the verdict chip and the "Back in N days" badge: the answer just changed the schedule. Tap **Next** while the professor is still talking to show you never have to wait. On one question, tap **Ask it another way**.
2. **"Where do the questions come from?" (about 60 seconds).** Tap the round blue Scan button and scan the printed slide live. Cards appear in about 5 seconds. Edit one, save, and Cold Call the new deck right away, so the class sees their own slide become a spoken question.
3. **The schedule (about 45 seconds).** Open a flashcard review, flip a card and point at the interval under each rating button. Mention that Cold Call ratings land in the same schedule.
4. **Accessibility by design (about 45 seconds).** Triple-click to turn on VoiceOver and run one Cold Call turn. Focus jumps to the result, then to Next question, on its own. A blind student can study a whole deck by voice. Triple-click to turn it off.
5. **The rest, only if time allows (about 30 seconds).** Pick one: the widget, "Hey Siri, cold call me in SnapStudy", the Concept Map, or switching Appearance to Heights and back.

**Before you start:** Natural voice on, 5-question sessions, and don't run any voice tests in the hour before (the voice model allows 10 requests a minute and 100 a day).

## 1. Cold Call: the product

- **What happens:** the professor reads a card's question aloud, you answer by voice, Gemini judges the meaning of your answer, and you get a verdict, a spoken reaction and a new due date.
- **Three tones:** Supportive, Socratic and Sassy. Sassy gives playful attitude when you're wrong, teases the answer and never the person, and still teaches the key idea.
- **The AI suggests, the code decides.** The final rating comes from plain Swift rules in `ColdCallPolicy`, not from the model:
  - "I don't know" or silence skips the AI and counts as Again.
  - Incorrect is always Again.
  - Partial is capped at Hard.
  - Vague or partial answers get one follow-up, never more, and after a follow-up the best rating is Hard.
  - That keeps grading predictable and unit tested.
- **Never the same question twice (say this, then tap Ask it another way):** "It doesn't just read your flashcards back to you. Each card remembers the last three ways it was asked, and Gemini is told not to reuse them, so you have to recall the idea instead of recognizing the wording."
- **No giveaways.** A playful tone can slip a clue into a question. Gemini is told the answer it must not hint at, and then a small tested Swift check, `ColdCallPolicy.leaksAnswer`, rejects any reworded question that uses a key word from the answer. "The AI is told not to give hints, but the code doesn't just trust it."
- **Fast and never stuck:**
  - Grading takes about 1.5 seconds, using Gemini's fast model first with the bigger model as backup. I measured, and the bigger model kept timing out at 15 seconds.
  - Next works while the professor is still talking.
  - If Gemini is down, the question falls back to its last safe wording and you rate yourself.
  - If the voice hits its rate limit, the iPhone voice takes over for a minute with no dead air.
- **Queue:** due cards first, then the ones you know least.

**Why out loud (say this):** "Psychologists call it the production effect. Saying an answer out loud makes it more memorable than reading it silently, because you remember saying it. The research also says the boost comes from contrast, so SnapStudy mixes silent flashcards with spoken Cold Call instead of making everything spoken. And answering from memory, out loud, is retrieval practice, one of the strongest study techniques we know."

### The natural voice, and the static bug

- Gemini text-to-speech with the voice "Charon". Questions are fetched ahead of time, and feedback is streamed so it starts right away.
- **Story worth telling:** every whole clip ended with a short loud burst of static. I measured the loudness at the end of each clip, found the pattern, and wrote a trimmer that finds the silence before the burst and cuts there. A debug check now measures both whole and streamed clip endings.
- I first tried Gemini's Live API, but it answered the questions instead of reading them, so I switched to the text-to-speech model.

## 2. Why not just use ChatGPT? (say this if asked, and be ready to be asked)

"You can paste a slide into ChatGPT and get flashcards. That works once. Studying isn't a one-time answer; it's a habit over weeks. SnapStudy does the parts a chat window can't:"
- **It remembers and schedules.** Every card comes back right before you'd forget it, on a schedule I wrote by hand.
- **No prompting.** Point the camera and the prompt, format and quality rules are built in.
- **It comes to you:** reminders, a home screen widget, Siri and Spotlight.
- **Cold Call is a different kind of studying:** spoken, graded on meaning, with follow-ups, new wording every time, and results that feed the schedule.
- **The rules aren't the AI's.** The model suggests; tested code decides the rating and blocks giveaways.

"What a chatbot still does better is open-ended explanation, and I chose not to compete with that."

## 3. The engine: from a photo to a question in about 5 seconds

1. VisionKit document camera, wrapped for SwiftUI (`DocumentScannerView`).
2. The Vision framework reads the text on the device. PDFs use their built-in text, and transparent images are flattened onto white first.
3. Pages with almost no text (diagrams) go to Gemini as images (`PagePlanner`).
4. Gemini returns cards as structured JSON that decodes straight into Swift types: about one card per page, 12 to 20 per deck. The fast model writes them in about 5 seconds, down from 47 to 60 with the bigger model.
5. Up to 40,000 characters per deck. If a lecture is longer, the app says how much it covered instead of silently dropping the rest.
6. Everything syncs through Firestore.

## 4. The scheduler (modified SM-2, written by hand)

- Again: back in 10 minutes, a lapse is counted, ease drops by 0.2.
- First success: 1 day (3 if Easy). Second: 6 days (3 if Hard, 8 if Easy).
- After that: interval times a multiplier. Hard is 1.2, Good is the card's ease, Easy is ease times 1.3. It always grows by at least a day.
- Ease follows the SM-2 formula and never goes below 1.3.
- Due dates land at the start of the day. Mastered means an interval of 21 days or more.
- **Why it's good:** one pure function with `now` and `calendar` passed in, so it's fully unit tested with no Firebase and no real clock.
- **Cold Call feeds it:** a spoken answer becomes a rating through the same function as a tapped one.

## 5. Accessibility by design

Say it this way: "Accessibility isn't a setting you have to find. It's how the app is built."

- **Cold Call is study without a screen.** The professor reads each question aloud, you answer out loud, and the AI grades the meaning, so a blind student can study a whole deck by voice.
  - VoiceOver focus follows the session. When the professor finishes, focus moves to Answer out loud, then to the result ("Correct. Back in 6 days."), then to Next question.
  - With VoiceOver on, the microphone only listens after a double tap, so VoiceOver's own voice is never recorded as an answer.
  - "Hey Siri, cold call me in SnapStudy" always works for VoiceOver users, and home has a "Cold call me" button two swipes from launch.
- **Readable your way.** Index Card uses SF Pro, and one switch changes it to Atkinson Hyperlegible, a Braille Institute typeface where I, l and 1 can't be confused.
- **Dynamic Type everywhere.** At the largest text sizes layouts restack, the Scan button moves into the toolbar, and long cards scroll instead of being cut off.
- **VoiceOver reads what matters.** The flashcard reads only the side that's showing, so the answer is never spoiled, and rating buttons say the full result.
- **Respects system settings.** Reduce Motion turns the card flip into a fade, and every theme color passes a 4.5:1 contrast unit test.

**Live demo tip:** in the iPhone's Settings, go to Accessibility, then Accessibility Shortcut, and pick VoiceOver. Triple-clicking the side button then turns VoiceOver on and off on stage.

## 6. Supporting features (mention briefly)

- **Index Card look:** the default theme matches the app icon, a white index card with a red line and light blue rules on bright blue. The Cold Call question appears in the icon's speech bubble. The ruled lines are drawn in code, and a tested calculation (`RuledLayout`) puts the answer text exactly on the rules. Classic and Heights are one tap away.
- **Concept Map (Labs):** two Gemini passes find concepts and cross-course links. `ConceptGraphCleaner` fixes the AI output, and `ForceLayout`, a force-directed layout I wrote from scratch, draws it. Colors come from live mastery. "Why not a library? I wanted to understand it, and it's about 150 lines."
- **Siri, widgets and Spotlight (Labs):** App Intents including "Cold Call Me". The widget can't use Firebase, so the app shares a small snapshot file through an App Group, and widget ratings go into a queue the app applies when it opens. UserDefaults reached disk too late, so atomic JSON files fixed the stale widget.

## Safety net (say this if asked about risk)

- Experimental features (Concept Map, Siri and Widgets) sit behind Labs toggles and are fully hidden when off. Cold Call graduated from Labs once it was stable.
- New Firestore data only adds optional fields, so old versions keep working.
- Tags `demo-safe-1` to `demo-safe-15` mark known-good versions to roll back to, and the code is backed up in a private GitHub repository.
- 152 unit tests cover the scheduler, grading rules, the giveaway check, wording history, graph cleanup, layout, ruled-line spacing, audio trimming, the voice rate-limit fallback, widget storage and contrast.

## Likely questions

- **Why not ChatGPT?** See section 2.
- **Why Gemini?** Structured JSON output means cards decode directly, Firebase AI Logic keeps the API key out of the app, and the fast model keeps both generation and grading in a few seconds.
- **Is the data private?** Firestore rules let only the signed-in user read their own documents. OCR happens on the device.
- **What if the AI fails?** Card generation shows an error and a retry. Cold Call falls back to its last safe wording and to manual rating. The voice falls back to the iPhone voice.
- **What does it cost to run?** Every deck and every graded answer is a Gemini call, so there are daily limits per user. The voice model is the tightest limit (100 requests a day on my tier), which is why the app falls back to the iPhone voice gracefully.
- **What's next?** Cold call prep for case-method programs, MBA first and then law: upload tomorrow's case and get cold called on it tonight. Then shared class decks, where one person scans and the section gets a link.
- **What was hardest?** The audio static (found by measuring, not guessing), and deciding why someone would use this instead of a chatbot.

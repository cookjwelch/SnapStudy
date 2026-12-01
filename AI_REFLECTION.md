# AI Reflection: Building SnapStudy with an AI Pair Programmer

*Draft. Notes in [brackets] are for me to fill in or cut before submitting.*

## The short version

I built SnapStudy, an iPhone app that turns class slides into flashcards and schedules them with spaced repetition, with Claude Code working inside Xcode as my pair programmer. I wrote the specs, made the product and design decisions, tested on my phone, and decided what shipped. The AI wrote most of the code, ran the builds and tests, and checked its own work in the Simulator.

The most useful thing I learned is that the AI is not the hard part anymore. Deciding what to build, writing it down clearly, and verifying that it actually works is the hard part, and that part stayed mine.

## By the numbers

| | |
|---|---|
| Build period with Claude Code | Nov 22 to Dec 1, 2026 (10 days) |
| App code | about 12,700 lines of Swift in 75 files |
| Unit tests | 150 tests, about 1,600 lines |
| Commits | 103 |
| Known-good checkpoints | 14 tagged versions (`demo-safe-1` to `demo-safe-14`) |
| Specs I wrote for the AI | 9 Markdown documents (CLAUDE.md, MOONSHOTS.md, HEIGHTS_THEME.md, INDEX_CARD_THEME.md, BETA.md, SIRI_WIDGETS.md and others) |

### Total tokens: about 817 million

I measured this from the saved Claude Code session logs on my Mac, by adding up the token counts recorded with every AI response.

| Kind of token | Count | What it is |
|---|---|---|
| Cache reads | 800.6 million | The AI re-reading the project and conversation it had already seen |
| Cache writes | 14.7 million | New context being stored for re-reading |
| Output | 2.0 million | Everything the AI wrote: code, explanations, test plans, commands |
| Fresh input | 8 thousand | Uncached input |
| **Total** | **about 817 million** | Across 4,441 AI responses |

About 559 million of those were the main conversation with me. The other 258 million were helper agents the AI started to do parallel work, mostly testing the app in the Simulator and reviewing code.

Two things surprised me about this number:

- **98% of it is re-reading.** Every time I asked for something, the AI re-read the project rules, the files it was working on, and our conversation so far. Caching makes that cheap and fast, but it shows that context is the real cost of AI work, not the code it writes.
- **The AI wrote about 2 million tokens**, roughly 1.5 million words if it were all prose. Most of it was code, tool commands and test reports, not chat.

What the count does not include: planning conversations I had outside Xcode, the weeks of class before this build, and the app's own Gemini calls (card generation, grading and the natural voice), which are a separate bill.

## How I worked with the AI

**I wrote specs before code.** Each big feature started as a Markdown spec I wrote: the Concept Map, Cold Call, the Heights theme, the Index Card theme, beta readiness. Each spec had milestones. The AI had to read the spec, give me a short plan, and wait for my OK before writing anything. CLAUDE.md held the rules that applied to every session, like "build after every change", "keep Firebase code in the services", and "do not change the scheduler rules without asking me".

**I protected the working version.** Every feature lived on its own git branch. Nothing went into `main` until I said "merge", and every merge got a `demo-safe` tag I could roll back to. With a live demo on the line, that safety net mattered more than speed.

**I made the AI prove things.** I asked for unit tests on every piece of pure logic (the scheduler, the grading rules, the ruled-line math, the contrast checks), and I asked the AI to test real flows in the Simulator, not just say they worked. Near the end I had it run a full QA pass with three parallel helper agents: one on the main workflows, one on sign-in and guest flows, and one doing a code review. That pass found real bugs, including one that silently erased a card's flag when you rated it.

**I kept the decisions.** The AI suggested and I chose: keep Heights as an option instead of the default, Atkinson Hyperlegible only in the default look, Sassy instead of "Tough Professor", the fast model first for grading. When I disagreed, it changed course.

## Where the AI was great

- **Speed on the unglamorous parts.** App Check, Firestore rules, account deletion, guest mode, widget plumbing and App Intents would each have taken me days. They took hours.
- **Measuring instead of guessing.** When grading felt slow, the AI read the logs and found the main Gemini model was hitting a 15-second timeout before the backup answered. We moved grading to the faster model and it went from about 15 seconds to under 2. When the voice had static, it wrote a check that measured the loudness at the end of each clip instead of tweaking code blind.
- **Explaining its work.** Every change came with a few sentences I could repeat in my presentation, which made me understand my own app better.

## Where I had to step in

- **It tested what it built, not what users do.** The review card cut off long questions with "…". The AI had only ever tested short questions. I found it by using the app, asked "did we test for this?", and the honest answer was no.
- **It could not judge taste.** It put Atkinson Hyperlegible in the Heights theme, and I said no. It thought a font looked right at 1x zoom and was wrong.
- **It missed things it couldn't see.** The Sassy professor sometimes hinted at answers in its questions. The cause was that the AI rewriting the questions never saw the answer, so it couldn't tell a joke from a clue. The fix was to give it the answer to avoid and add a small piece of plain Swift that checks every reworded question against the answer before it's spoken. The AI is told not to give hints, but the code doesn't just trust it.
- **Real-world limits.** The natural voice turned out to be capped at 10 requests a minute and 100 a day. Nothing in the code told us that. I found it in the Gemini dashboard, and then we added a fallback.
- **Process mistakes.** A merge once deleted my Firebase config file from disk, because older versions tracked it in git. The live Firestore rules were older than the rules file in the project, so flagging cards failed until I republished them. Neither was a code bug, and both needed a human to notice.

[Add one or two moments of my own here, ideally something that changed how I worked.]

## The hard question: why not just use ChatGPT or Claude?

This was the hardest part of the project, harder than any code. Anyone can take a photo of a slide, paste it into ChatGPT, and say "make me flashcards". That works. So why would a student download SnapStudy?

My answer is that **the product is not the AI, it's the system around the AI.** A chatbot gives you a good answer once. Studying is not a one-time answer; it's a habit over weeks. Here is what a chat window can't do, and what SnapStudy is built around:

1. **It remembers, and it schedules.** ChatGPT makes cards and forgets them. SnapStudy keeps every card and uses a spaced-repetition scheduler I wrote by hand (a modified SM-2) to bring each one back right before you'd forget it. That scheduling is the actual learning science, and it's plain Swift with unit tests, not AI.
2. **It removes the prompting.** With a chatbot, the student has to know what to ask, every time. In SnapStudy you point the camera at a page and the prompt, the format and the quality rules are already built in.
3. **It comes to you.** A reminder when cards are due, a home screen widget you can answer from, Siri ("Hey Siri, cold call me in SnapStudy"), Spotlight. A chatbot waits for you to open it.
4. **Cold Call is a different kind of studying.** Saying an answer out loud and having to retrieve it from memory beats rereading. That's the production effect plus retrieval practice. SnapStudy asks each question in new words every time so you can't coast on recognizing the wording, grades the meaning of what you said, follows up when you're vague, and feeds the result back into your schedule. You could approximate one round of that in a voice chat with an AI, but it wouldn't remember the card or schedule it.
5. **The rules don't belong to the AI.** In Cold Call the AI suggests a grade, but plain Swift rules decide the final rating: a wrong answer is always Again, and needing a follow-up caps you at Hard. The same goes for the giveaway check on reworded questions. A chatbot asks you to trust it; SnapStudy uses AI where it's good (reading messy slides, writing questions, judging meaning) and plain code where trust matters.
6. **It's built for everyone.** Accessibility by design: VoiceOver can run a whole Cold Call session hands-free, text scales to the largest sizes, and there's an optional Atkinson Hyperlegible font.

What a chatbot still does better: open-ended explanations, "explain this like I'm five", and going down rabbit holes. I chose not to compete with that. SnapStudy is for the part of studying that a conversation is bad at, which is doing it again tomorrow, and the day after that.

The bigger lesson for me: when everyone has the same AI models, the value moves to what you build around them. That means the workflow, the data that builds up over time, the integration into the phone, the guardrails, and knowing your user.

[Add my own take: did classmates or testers say anything that confirmed or challenged this?]

## What I would do differently

- **Test with messy real content from day one:** long questions, transparent images, the largest text sizes. Most of my late bugs came from content nicer than real life.
- **Check service limits early.** I found the voice model's 100-requests-a-day cap with a week to go.
- **Write the "why not ChatGPT" answer first.** It shaped every good feature decision, and I would have cut some work sooner if I'd written it on day one.
- [Anything else from my own experience.]

## Closing

AI made it possible for one MBA student to build, in about ten days, an app with on-device text recognition, generative AI, a hand-written scheduler, a voice-driven study mode, widgets, Siri and a full theme system. It did not make the judgment calls easier. The best results came when I treated the AI like a fast, tireless junior teammate: clear instructions, small steps, proof that things work, and my name on every merge.

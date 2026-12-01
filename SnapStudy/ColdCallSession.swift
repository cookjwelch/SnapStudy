import Foundation
import Observation

/// Runs one cold call from start to summary. It owns the queue, the state
/// machine and the transcripts, and calls the speech layer, the grader, the
/// policy and the store. The view only shows `phase` and forwards button taps.
///
/// preparing -> asking -> listening -> grading -> feedback
///   -> (asking the follow-up -> listening -> grading -> feedback) at most once per card
///   -> next card ... -> summary
@MainActor
@Observable
final class ColdCallSession: Identifiable {
    enum Phase: Equatable {
        case preparing
        case asking
        /// Hold to talk: waiting for the button to be held down.
        case waitingToTalk
        case listening
        case typing
        case grading
        /// Grading failed, so the student picks the rating.
        case manualRating
        case feedback
        case summary
    }

    /// One card's exchange, shown in the summary.
    struct Turn: Identifiable {
        let id: String
        let card: Card
        var question: String
        var transcript = ""
        var followUp: String?
        var followUpTranscript: String?
        var grade: ColdCallGrade?
        var rating: Rating?
        var nextLabel: String?
        var nextDue: Date?
    }

    let id = UUID()
    let title: String
    let tone: ColdCallTone
    let holdToTalk: Bool
    let updatesSchedule: Bool
    let speech: SpeechIO
    let queue: [Card]

    private(set) var phase: Phase = .preparing
    private(set) var turns: [Turn] = []
    private(set) var currentIndex = 0
    /// The question or follow-up on screen. It is always shown as text, even when spoken.
    private(set) var prompt = ""
    private(set) var feedback = ""
    /// The grade behind the feedback on screen, for the verdict chip.
    private(set) var shownGrade: ColdCallGrade?
    /// When the card comes back, shown as a badge under the feedback instead of spoken.
    private(set) var scheduleNote: ScheduleNote?

    struct ScheduleNote: Equatable {
        let text: String        // "Back in 6 days"
        let isCorrect: Bool     // green when right, red otherwise
    }
    private(set) var voiceAvailable = false
    /// A short note about a fallback, like switching to typing.
    private(set) var notice: String?
    /// True once the professor has finished the last feedback for a card and the
    /// session is waiting for Next.
    private(set) var isWaitingForNext = false
    /// True while the professor reads the last feedback for a card. Next works then
    /// too: it cuts the feedback short and moves on.
    private(set) var isReadingFinalFeedback = false

    /// Next shows (and works) during the final feedback and after it, but not during
    /// the feedback before a follow-up question.
    var canGoToNext: Bool { isReadingFinalFeedback || isWaitingForNext }
    /// True while Gemini writes a new wording for "Ask it another way".
    private(set) var isRewording = false
    /// Rewordings used on this card, capped by ColdCallPolicy.maxRewordsPerCard.
    private(set) var rewordsThisCard = 0
    /// True while the main question waits for an answer (not during a follow-up).
    private(set) var isOnMainQuestion = false

    /// "Ask it another way" shows while the main question waits for an answer.
    var canAskAnotherWay: Bool {
        guard isOnMainQuestion, !isRewording, rewordsThisCard < ColdCallPolicy.maxRewordsPerCard else { return false }
        return phase == .listening || phase == .waitingToTalk || phase == .typing
    }

    @ObservationIgnored private let store: DeckStore
    @ObservationIgnored private var ended = false
    @ObservationIgnored private var hints: [String] = []
    @ObservationIgnored private var typingThisCard = false
    /// Set by "Type instead", so the rest of the session is typed too.
    @ObservationIgnored private var typingChosen = false
    @ObservationIgnored private var typingRequested = false
    @ObservationIgnored private var rewordRequested = false
    @ObservationIgnored private var skippedFeedback = false
    @ObservationIgnored private var listenFailures = 0
    @ObservationIgnored private var holdActive = false
    @ObservationIgnored private var answerContinuation: CheckedContinuation<String?, Never>?
    @ObservationIgnored private var ratingContinuation: CheckedContinuation<Rating?, Never>?
    @ObservationIgnored private var nextContinuation: CheckedContinuation<Void, Never>?

    @ObservationIgnored private let concept: String?

    /// `extraCards` fill the session when `cards` runs out, like a concept's neighbors.
    /// `concept` is a key term for speech recognition.
    @ObservationIgnored private let preparedQuestions: Task<[String: String], Never>?

    /// `preparedQuestions` is the spoken-question rewrite, started early on the setup
    /// screen so it is usually done by the time the session begins.
    init(title: String, cards: [Card], extraCards: [Card] = [], concept: String? = nil, length: Int,
         tone: ColdCallTone, holdToTalk: Bool, updatesSchedule: Bool, store: DeckStore, speech: SpeechIO,
         preparedQuestions: Task<[String: String], Never>? = nil) {
        self.title = title
        self.preparedQuestions = preparedQuestions
        self.queue = ColdCallPolicy.queue(from: cards, fillingWith: extraCards, length: length)
        self.concept = concept
        self.tone = tone
        self.holdToTalk = holdToTalk
        self.updatesSchedule = updatesSchedule
        self.store = store
        self.speech = speech
    }

    var correctCount: Int {
        turns.filter { $0.grade?.verdict == .correct }.count
    }

    /// The rated turns, for the summary. A card cut off by End is left out.
    var finishedTurns: [Turn] {
        turns.filter { $0.rating != nil }
    }

    // MARK: Running the session

    func run() async {
        voiceAvailable = await speech.requestPermissions()
        if voiceAvailable {
            speech.begin()
        } else {
            notice = "Microphone or speech recognition is off, so you'll type your answers."
        }
        let spoken: [String: String]
        if let preparedQuestions {
            spoken = await preparedQuestions.value
        } else {
            spoken = await ColdCallGrader.spokenQuestions(for: queue, tone: tone)
        }
        // A card Gemini couldn't reword is asked its last natural wording, or as written.
        let questions = queue.map { card in card.id.flatMap { spoken[$0] } ?? ColdCallPolicy.fallbackQuestion(for: card) }
        for (index, card) in queue.enumerated() {
            guard !ended else { break }
            currentIndex = index
            // The next question gets ready while this one is being answered.
            if index + 1 < questions.count { speech.prepare([questions[index + 1]]) }
            await runTurn(card, question: questions[index])
        }
        ended = true
        if voiceAvailable { speech.end() }
        phase = .summary
        logCompletion()
    }

    /// Stops at any time. Ratings already given are kept.
    func end() {
        guard !ended else { return }
        ended = true
        holdActive = false
        speech.stopSpeaking()
        speech.finishListening()
        answerContinuation?.resume(returning: nil)
        answerContinuation = nil
        ratingContinuation?.resume(returning: nil)
        ratingContinuation = nil
        nextContinuation?.resume()
        nextContinuation = nil
        // Show the summary right away, even if the questions are still being prepared.
        phase = .summary
        logCompletion()
    }

    private func runTurn(_ card: Card, question: String) async {
        turns.append(Turn(id: card.id ?? UUID().uuidString, card: card, question: question))
        let slot = turns.count - 1
        hints = ColdCallPolicy.recognitionHints(answer: card.back, concept: concept)
        typingThisCard = !voiceAvailable || typingChosen
        typingRequested = false
        listenFailures = 0
        feedback = ""
        shownGrade = nil
        scheduleNote = nil
        rewordsThisCard = 0

        var question = question
        await ask(question)
        store.rememberQuestion(question, for: card)

        // "Ask it another way" interrupts the wait for an answer, asks a new
        // wording, and then waits again. The answer is graded against the card either way.
        isOnMainQuestion = true
        var answer: String?
        while !ended {
            answer = await awaitAnswer()
            guard rewordRequested, !ended else { break }
            rewordRequested = false
            if let reworded = await reword(card, current: question) {
                question = reworded
                turns[slot].question = reworded
                await ask(reworded)
                store.rememberQuestion(reworded, for: card)
            }
        }
        isOnMainQuestion = false
        guard let firstAnswer = answer, !ended else { return }
        turns[slot].transcript = firstAnswer
        var grade = await gradeAnswer(firstAnswer, card: card, question: question, followUp: nil)
        guard !ended else { return }

        // At most one follow-up per card, and only for vague or partial answers.
        if let first = grade, ColdCallPolicy.shouldAskFollowUp(first, followUpAlreadyAsked: false) {
            turns[slot].followUp = first.followUp
            feedback = first.feedback
            shownGrade = first
            phase = .feedback
            await speech.speak(first.feedback)
            guard !ended else { return }
            await ask(first.followUp)
            guard let secondAnswer = await awaitAnswer(), !ended else { return }
            turns[slot].followUpTranscript = secondAnswer
            grade = await gradeAnswer(secondAnswer, card: card, question: question,
                                     followUp: .init(followUpQuestion: first.followUp, firstAnswer: firstAnswer))
            guard !ended else { return }
        }

        // If grading failed, the student picks the rating and the session carries on.
        let rating: Rating
        if let grade {
            rating = grade.rating
        } else {
            guard let chosen = await awaitManualRating() else { return }
            rating = chosen
        }
        turns[slot].grade = grade
        scheduleNote = apply(rating, to: card, slot: slot)

        feedback = grade?.feedback ?? ""
        shownGrade = grade
        phase = .feedback
        // Next is live while the professor talks, for anyone who doesn't want to wait.
        skippedFeedback = false
        isReadingFinalFeedback = true
        await speech.speak(feedback)
        isReadingFinalFeedback = false
        // Otherwise every answer waits for the student to tap Next, so there is time to read
        // and absorb the feedback. The next question is already being prepared meanwhile.
        if !skippedFeedback { await awaitNext() }
    }

    /// One new wording that avoids the current one and the card's saved history.
    private func reword(_ card: Card, current: String) async -> String? {
        rewordsThisCard += 1
        isRewording = true
        phase = .asking
        defer { isRewording = false }
        let history = store.cards.first { $0.id == card.id }?.recentQuestions ?? card.recentQuestions ?? []
        let avoiding = ColdCallPolicy.remembering(current, in: history)
        guard let reworded = await ColdCallGrader.reworded(card, avoiding: avoiding, tone: tone), !ended else {
            notice = "Couldn't reword that one. Give it a try as asked."
            return nil
        }
        return reworded
    }

    private func ask(_ text: String) async {
        prompt = text
        phase = .asking
        await speech.speak(text)
    }

    /// Grades one answer. Give-ups skip the AI. Returns nil when the AI can't be reached.
    private func gradeAnswer(_ transcript: String, card: Card, question: String,
                       followUp: ColdCallGrader.FollowUpContext?) async -> ColdCallGrade? {
        let followUpAsked = followUp != nil
        if ColdCallPolicy.isGiveUp(transcript) {
            return ColdCallPolicy.finalize(ColdCallPolicy.giveUpGrade(referenceAnswer: card.back),
                                           followUpAlreadyAsked: followUpAsked)
        }
        phase = .grading
        do {
            let raw = try await ColdCallGrader.grade(question: question, referenceAnswer: card.back,
                                                     transcript: transcript, tone: tone, followUp: followUp)
            return ColdCallPolicy.finalize(raw, followUpAlreadyAsked: followUpAsked)
        } catch {
            notice = error.localizedDescription
            return nil
        }
    }

    private var didLogCompletion = false

    /// One review_completed event per cold call, counts only.
    private func logCompletion() {
        guard !didLogCompletion else { return }
        didLogCompletion = true
        let ratings = finishedTurns.compactMap(\.rating)
        AnalyticsService.reviewCompleted(cardsReviewed: ratings.count,
                                         againCount: ratings.filter { $0 == .again }.count,
                                         source: .coldCall)
    }

    /// Saves the rating with the same store method review sessions use, unless
    /// this is practice only. Returns the badge saying when the card comes back.
    private func apply(_ rating: Rating, to card: Card, slot: Int) -> ScheduleNote? {
        // Use the latest copy of the card in case it changed while we were talking.
        let latest = store.cards.first { $0.id == card.id } ?? card
        let label = Scheduler.previewLabel(for: latest, rating: rating)
        turns[slot].rating = rating
        turns[slot].nextLabel = label
        guard updatesSchedule else { return nil }
        turns[slot].nextDue = store.record(rating, for: latest, source: ReviewLog.coldCallSource).dueDate
        return ScheduleNote(text: ColdCallPolicy.scheduleBadge(for: label),
                            isCorrect: rating == .good || rating == .easy)
    }

    // MARK: Getting an answer

    private func awaitAnswer() async -> String? {
        while !ended {
            if typingThisCard {
                phase = .typing
                return await withCheckedContinuation { answerContinuation = $0 }
            }
            if holdToTalk {
                phase = .waitingToTalk
                return await withCheckedContinuation { answerContinuation = $0 }
            }
            phase = .listening
            do {
                let text = try await speech.listen(hints: hints, endsOnSilence: true)
                if rewordRequested { return nil }
                if typingRequested { continue }
                return text
            } catch {
                if rewordRequested { return nil }
                noteListenFailure()
            }
        }
        return nil
    }

    /// Speech errors get one retry, then this card switches to typing.
    private func noteListenFailure() {
        listenFailures += 1
        if listenFailures >= 2 {
            typingThisCard = true
            notice = "Couldn't hear that, so type this answer."
        } else {
            notice = "Couldn't hear that. Try once more."
        }
    }

    private func resumeAnswer(_ text: String) {
        notice = nil
        answerContinuation?.resume(returning: text)
        answerContinuation = nil
    }

    private func awaitManualRating() async -> Rating? {
        phase = .manualRating
        return await withCheckedContinuation { ratingContinuation = $0 }
    }

    private func awaitNext() async {
        guard !ended else { return }
        isWaitingForNext = true
        await withCheckedContinuation { nextContinuation = $0 }
        isWaitingForNext = false
    }

    // MARK: Button actions from the view

    /// "I'm done" in tap mode.
    func finishAnswer() {
        speech.finishListening()
    }

    /// Hold to talk: the button went down.
    func beginHold() {
        guard phase == .waitingToTalk else { return }
        holdActive = true
        phase = .listening
        Task {
            // A very quick tap may already be over.
            guard holdActive else {
                phase = .waitingToTalk
                return
            }
            do {
                let text = try await speech.listen(hints: hints, endsOnSilence: false)
                if rewordRequested {
                    resumeAnswer("")
                } else if typingRequested {
                    phase = .typing
                } else if text.isEmpty {
                    notice = "Hold the button down while you talk."
                    phase = .waitingToTalk
                } else {
                    resumeAnswer(text)
                }
            } catch {
                if rewordRequested {
                    resumeAnswer("")
                    return
                }
                noteListenFailure()
                phase = typingThisCard ? .typing : .waitingToTalk
            }
        }
    }

    /// Hold to talk: the button was let go.
    func endHold() {
        holdActive = false
        speech.finishListening()
    }

    /// "Ask it another way": stops waiting for this answer so the card can be reworded.
    func askAnotherWay() {
        guard canAskAnotherWay else { return }
        rewordRequested = true
        if speech.isListening {
            speech.finishListening()
        } else {
            answerContinuation?.resume(returning: nil)
            answerContinuation = nil
        }
    }

    func typeInstead() {
        typingChosen = true
        typingThisCard = true
        if speech.isListening {
            typingRequested = true
            speech.finishListening()
        } else if phase == .waitingToTalk {
            phase = .typing
        }
    }

    func submitTyped(_ text: String) {
        guard phase == .typing else { return }
        resumeAnswer(text)
    }

    func chooseRating(_ rating: Rating) {
        ratingContinuation?.resume(returning: rating)
        ratingContinuation = nil
    }

    func next() {
        if let nextContinuation {
            nextContinuation.resume()
            self.nextContinuation = nil
        } else if isReadingFinalFeedback {
            // Tapped while the professor is still talking: stop the voice and move on.
            skippedFeedback = true
            speech.stopSpeaking()
        }
    }
}

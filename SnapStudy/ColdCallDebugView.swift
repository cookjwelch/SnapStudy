#if DEBUG
import SwiftUI

/// Debug builds only: answer a card by typing or out loud to check the speech
/// layer, the AI grader and the follow-up rules. Nothing here changes a schedule.
struct ColdCallDebugView: View {
    @Environment(DeckStore.self) private var store
    @State private var cardID: String?
    @State private var tone: ColdCallTone = .supportive
    @State private var answer = ""
    @State private var firstAnswer = ""
    @State private var pendingFollowUp: String?
    @State private var grade: ColdCallGrade?
    @State private var isGrading = false
    @State private var errorMessage: String?
    @State private var speech = SystemSpeechIO()
    @State private var voiceAllowed = false
    @State private var holdToTalk = false
    @State private var voiceMessage: String?
    @State private var voiceCheck: String?
    @State private var isCheckingVoice = false

    private var card: Card? {
        store.cards.first { $0.id == cardID }
    }

    var body: some View {
        Form {
            Section("Card") {
                Picker("Card", selection: $cardID) {
                    Text("Choose a card").tag(String?.none)
                    ForEach(store.cards) { card in
                        Text(card.front).lineLimit(1).tag(card.id)
                    }
                }
                if let card {
                    Text(card.back)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Picker("Tone", selection: $tone) {
                    ForEach(ColdCallTone.allCases) { Text($0.rawValue).tag($0) }
                }
            }

            Section(pendingFollowUp.map { "Follow-up: \($0)" } ?? "Your answer") {
                TextField("Type what you would say", text: $answer, axis: .vertical)
                Button("Grade") { Task { await gradeAnswer() } }
                    .disabled(card == nil || isGrading)
                if isGrading { ProgressView() }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            voiceSection

            if let grade {
                Section("Result") {
                    LabeledContent("Verdict", value: grade.verdict.rawValue.capitalized)
                    LabeledContent("Rating", value: grade.rating.label)
                    Text(grade.feedback)
                    if !grade.followUp.isEmpty {
                        Text("Follow-up: \(grade.followUp)").italic()
                    }
                }
            }
        }
        .navigationTitle("Grading preview")
        .onChange(of: cardID) { reset() }
        .task {
            voiceAllowed = await speech.requestPermissions()
            if voiceAllowed { speech.begin() }
        }
        .onDisappear { speech.end() }
    }

    @ViewBuilder
    private var voiceSection: some View {
        Section {
            if voiceAllowed {
                Toggle("Hold to talk", isOn: $holdToTalk)
                LabeledContent("Voice", value: speech.voiceDescription)
                Button("Read the question aloud") {
                    Task { await speech.speak(pendingFollowUp ?? card?.front ?? "") }
                }
                .disabled(card == nil || speech.isSpeaking || speech.isListening)
                if speech.isListening {
                    LevelMeter(level: speech.level)
                    Text(speech.liveTranscript.isEmpty ? "Listening..." : speech.liveTranscript)
                        .foregroundStyle(speech.liveTranscript.isEmpty ? .secondary : .primary)
                }
                ListenButton(holdToTalk: holdToTalk, isListening: speech.isListening,
                             start: { Task { await answerByVoice() } },
                             finish: { speech.finishListening() })
                    .disabled(card == nil || isGrading || speech.isSpeaking)
            } else {
                Text("Microphone or speech recognition is off, so type your answer above.")
                    .foregroundStyle(.secondary)
            }
            if let voiceMessage {
                Text(voiceMessage).foregroundStyle(.orange)
            }
            Button("Check natural voice") {
                Task {
                    isCheckingVoice = true
                    voiceCheck = await NaturalSpeechIO.roundTrip(
                        card?.front ?? "Walk me through it: what is net present value, and why do we discount future cash flows?")
                    isCheckingVoice = false
                }
            }
            .disabled(isCheckingVoice)
            if isCheckingVoice { ProgressView() }
            Button("Time the AI calls") {
                Task {
                    isCheckingVoice = true
                    voiceCheck = await ColdCallGrader.timingCheck(cards: Array(store.cards.prefix(8)))
                    isCheckingVoice = false
                }
            }
            .disabled(isCheckingVoice || store.cards.isEmpty)
            Button("Check clip edges") {
                Task {
                    isCheckingVoice = true
                    voiceCheck = await NaturalSpeechIO.edgeCheck()
                    isCheckingVoice = false
                }
            }
            .disabled(isCheckingVoice)
            // Feedback is streamed, unlike the whole clips above. Uses 3 voice requests.
            Button("Check streamed endings") {
                Task {
                    isCheckingVoice = true
                    voiceCheck = await NaturalSpeechIO.streamEdgeCheck()
                    isCheckingVoice = false
                }
            }
            .disabled(isCheckingVoice)
            if let voiceCheck {
                Text(voiceCheck)
                    .font(.footnote)
                    .textSelection(.enabled)
            }
        } header: {
            Text("Voice")
        }
    }

    /// Listens, grades what was heard, then reads the feedback and any follow-up aloud.
    private func answerByVoice() async {
        guard let card, !speech.isListening else { return }
        voiceMessage = nil
        do {
            answer = try await speech.listen(hints: ColdCallPolicy.recognitionHints(answer: card.back),
                                             endsOnSilence: !holdToTalk)
        } catch {
            voiceMessage = "\(error.localizedDescription) Try again or type your answer."
            return
        }
        await gradeAnswer()
        if let grade {
            await speech.speak([grade.feedback, pendingFollowUp ?? ""].joined(separator: " "))
        }
    }

    private func reset() {
        answer = ""
        firstAnswer = ""
        pendingFollowUp = nil
        grade = nil
        errorMessage = nil
    }

    /// Mirrors what a cold call session will do: give-ups skip the AI, the policy
    /// decides the final rating, and at most one follow-up is asked per card.
    private func gradeAnswer() async {
        guard let card else { return }
        let followUpAsked = pendingFollowUp != nil
        errorMessage = nil
        isGrading = true
        defer { isGrading = false }

        let raw: ColdCallGrade
        if ColdCallPolicy.isGiveUp(answer) {
            raw = ColdCallPolicy.giveUpGrade(referenceAnswer: card.back)
        } else {
            do {
                raw = try await ColdCallGrader.grade(
                    question: card.front,
                    referenceAnswer: card.back,
                    transcript: answer,
                    tone: tone,
                    followUp: pendingFollowUp.map { .init(followUpQuestion: $0, firstAnswer: firstAnswer) }
                )
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }

        let final = ColdCallPolicy.finalize(raw, followUpAlreadyAsked: followUpAsked)
        grade = final
        if ColdCallPolicy.shouldAskFollowUp(final, followUpAlreadyAsked: followUpAsked) {
            firstAnswer = answer
            pendingFollowUp = final.followUp
        } else {
            pendingFollowUp = nil
        }
        answer = ""
    }
}

/// Debug builds only: start a full cold call on any deck before the real entry points exist.
struct ColdCallDebugLauncher: View {
    @Environment(DeckStore.self) private var store
    @State private var deck: Deck?

    var body: some View {
        List(store.decks) { deck in
            Button(deck.title) { self.deck = deck }
        }
        .navigationTitle("Cold call a deck")
        .sheet(item: $deck) { deck in
            ColdCallSetupView(title: deck.title, cards: store.cards(in: deck))
        }
    }
}
#endif

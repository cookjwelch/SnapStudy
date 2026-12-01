import SwiftUI

/// Session setup: length, tone, Hold to talk, and whether ratings count.
struct ColdCallSetupView: View {
    let title: String
    let cards: [Card]
    /// Used when `cards` runs out, like a concept's neighbors.
    var extraCards: [Card] = []
    var concept: String?

    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @AppStorage(LabsKey.coldCallLength) private var length = 8
    @AppStorage(LabsKey.coldCallTone) private var tone: ColdCallTone = .supportive
    @AppStorage(LabsKey.coldCallHoldToTalk) private var holdToTalk = false
    @AppStorage(LabsKey.coldCallUpdatesSchedule) private var updatesSchedule = true
    @AppStorage(LabsKey.coldCallNaturalVoice) private var naturalVoice = true
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @State private var session: ColdCallSession?
    /// The spoken-question rewrite, started as soon as this screen opens.
    @State private var preparedQuestions: Task<[String: String], Never>?

    /// What the rewrite depends on. Changing either one starts it over.
    private struct RewriteChoice: Equatable {
        let length: Int
        let tone: ColdCallTone
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Questions", selection: $length) {
                        ForEach([5, 8, 10], id: \.self) {
                            Text("\($0)").tag($0).accessibilityLabel("\($0) questions")
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Number of questions")
                    Picker("Professor", selection: $tone) {
                        ForEach(ColdCallTone.allCases) { Text($0.rawValue).tag($0) }
                    }
                } footer: {
                    Text("Due cards come first, then the ones you know least.")
                }
                .themedRow(.plain)
                Section {
                    Toggle(isOn: $naturalVoice) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Natural voice")
                            Text("A natural Gemini voice. Needs internet, and falls back to the iPhone voice.")
                                .font(theme.text(.footnote))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Hold to talk", isOn: $holdToTalk)
                    Toggle("Update my study schedule", isOn: $updatesSchedule)
                } footer: {
                    Text(voiceOverOn
                         ? "With VoiceOver on, the microphone only listens after you double tap Answer out loud, so VoiceOver itself is never recorded. Double tap again when you're done. With the schedule off, the cold call is practice only and your schedule doesn't change."
                         : "Hold to talk only listens while you hold the button, which works better in a noisy room. With the schedule off, the cold call is practice only and your schedule doesn't change.")
                }
                .themedRow(.plain)
            }
            .themedListBackground()
            .navigationTitle("Cold Call")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    session = ColdCallSession(title: title, cards: cards, extraCards: extraCards,
                                              concept: concept, length: length, tone: tone,
                                              holdToTalk: holdToTalk || voiceOverOn, updatesSchedule: updatesSchedule,
                                              store: store,
                                              speech: naturalVoice ? NaturalSpeechIO() : SystemSpeechIO(),
                                              preparedQuestions: preparedQuestions)
                } label: {
                    Text("Start cold call").font(theme.text(.headline)).frame(maxWidth: .infinity)
                }
                .themedPrimaryButton()
                .controlSize(.large)
                .disabled(cards.isEmpty)
                .padding()
            }
            // Start rewording the questions now, while the options are being picked.
            .task(id: RewriteChoice(length: length, tone: tone)) {
                preparedQuestions?.cancel()
                let queue = ColdCallPolicy.queue(from: cards, fillingWith: extraCards, length: length)
                let tone = tone
                preparedQuestions = Task { await ColdCallGrader.spokenQuestions(for: queue, tone: tone) }
            }
            .fullScreenCover(item: $session, onDismiss: { dismiss() }) { session in
                ColdCallView(session: session)
            }
        }
    }
}

/// The live cold call: question, live transcript, then the verdict and feedback.
struct ColdCallView: View {
    let session: ColdCallSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    var body: some View {
        NavigationStack {
            Group {
                if session.phase == .summary {
                    ColdCallSummaryView(session: session)
                } else {
                    ColdCallTurnView(session: session)
                }
            }
            .themedPage()
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            // Heights: the same maroon header band as the review screen.
            .themedNavigationBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if session.phase == .summary {
                        Button("Done") { dismiss() }
                    } else {
                        Button("End", role: theme.isClassic ? .destructive : nil) { session.end() }
                            // Index Card's bar is brand blue, the same as the usual button tint.
                            .tint(theme.isIndexCard ? theme.textOnHeader : nil)
                    }
                }
            }
        }
        .task { await session.run() }
        .onDisappear { session.end() }
    }
}

/// One card's exchange in progress.
private struct ColdCallTurnView: View {
    let session: ColdCallSession
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @AccessibilityFocusState private var focus: ColdCallFocus?

    /// VoiceOver focus follows the session, so a blind student never has to hunt for the
    /// next control. It only moves after the professor has finished speaking, so VoiceOver
    /// and the professor's voice never talk over each other.
    private func moveFocus() {
        guard voiceOverOn else { return }
        switch session.phase {
        case .waitingToTalk:
            focus = .answer
        case .typing:
            focus = .typing
        case .manualRating:
            focus = .rating
        case .feedback where session.isWaitingForNext:
            // The badge says the verdict and when the card comes back; Next is one swipe after it.
            focus = session.scheduleNote != nil ? .badge : .next
        default:
            break
        }
    }

    var body: some View {
        if theme.isIndexCard {
            // Index Card draws the whole screen on the brand blue, so everything on it
            // uses the on-brand theme (white text, white pills). The speech card and the
            // answer field keep the normal theme.
            content
                .environment(\.theme, theme.onBrand())
                .tint(theme.onBrand().textPrimary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.headerBackground.ignoresSafeArea())
        } else {
            content
        }
    }

    /// The colors for things drawn straight on the screen. On Index Card's blue screen
    /// that's the on-brand theme, since this view's own `theme` is the normal one.
    private var screenTheme: Theme {
        theme.isIndexCard ? theme.onBrand() : theme
    }

    /// The professor's question: plain text, or a speech bubble card in Index Card.
    @ViewBuilder
    private var question: some View {
        if theme.isIndexCard {
            SpeechCard {
                IndexCardLabel("PROFESSOR ASKS", kind: .question)
                Text(session.prompt)
                    .font(theme.display(22, relativeTo: .title2, weight: .bold))
                    .foregroundStyle(theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            } ruled: {
                Color.clear.frame(height: 6)
            }
            .environment(\.theme, theme)
        } else {
            Text(session.prompt)
                .font(theme.display(24, relativeTo: .title2, classic: .app(.title2, weight: .semibold)))
                .foregroundStyle(theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// The question, then what's happening now (listening, grading, feedback), then any notice.
    private var turnDetails: some View {
        VStack(alignment: .leading, spacing: 16) {
            question
            ColdCallTurnStatus(session: session, focus: $focus)
            if let notice = session.notice {
                Label(notice, systemImage: "info.circle")
                    .font(theme.text(.footnote))
                    .foregroundStyle(screenTheme.dueText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var content: some View {
        VStack(spacing: 20) {
            if theme.isIndexCard {
                IndexCardColdCallTopBar(total: session.queue.count, current: session.currentIndex, tone: session.tone)
            } else {
                ProgressDots(total: session.queue.count, current: session.currentIndex)
            }

            if session.phase == .preparing {
                Spacer()
                if theme.isIndexCard {
                    ProgressView("Getting your questions ready...")
                        .foregroundStyle(screenTheme.textPrimary)
                        .tint(screenTheme.textPrimary)
                } else {
                    ProgressView("Getting your questions ready...")
                }
                Spacer()
            } else {
                // Index Card at the largest text sizes: the controls scroll with the question,
                // so the question isn't squeezed into a small box above big controls.
                if theme.isIndexCard && dynamicTypeSize.isAccessibilitySize {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            turnDetails
                            ColdCallTurnControls(session: session, focus: $focus, fieldTheme: theme)
                        }
                    }
                } else {
                    ScrollView { turnDetails }
                    ColdCallTurnControls(session: session, focus: $focus, fieldTheme: theme)
                }
            }
        }
        .padding()
        .onChange(of: session.phase) { moveFocus() }
        .onChange(of: session.isWaitingForNext) { moveFocus() }
    }
}

/// The controls VoiceOver focus can jump to during a cold call.
private enum ColdCallFocus: Hashable {
    case answer, typing, rating, badge, next
}

/// The middle of the screen: live transcript, thinking, or the verdict and feedback.
private struct ColdCallTurnStatus: View {
    let session: ColdCallSession
    var focus: AccessibilityFocusState<ColdCallFocus?>.Binding
    @Environment(\.theme) private var theme

    var body: some View {
        switch session.phase {
        case .listening:
            if theme.isIndexCard {
                IndexCardLabel("YOU'RE SAYING")
            }
            LevelMeter(level: session.speech.level)
            Text(session.speech.liveTranscript.isEmpty ? "Listening..." : session.speech.liveTranscript)
                .font(theme.text(.title3))
                .foregroundStyle(session.speech.liveTranscript.isEmpty ? theme.textMuted : theme.textPrimary)
        case .asking where session.isRewording:
            ProgressView("Finding another way to ask...")
                .foregroundStyle(theme.textPrimary)
                .tint(theme.textPrimary)
        case .grading:
            if theme.isIndexCard {
                // White on the blue screen, where the default gray is hard to read.
                ProgressView("Thinking...")
                    .foregroundStyle(theme.textPrimary)
                    .tint(theme.textPrimary)
            } else {
                ProgressView("Thinking...")
            }
        case .feedback:
            if let grade = session.shownGrade {
                VerdictChip(verdict: grade.verdict)
            }
            Text(session.feedback)
                .font(theme.text(.title3))
                .foregroundStyle(theme.textPrimary)
            if let note = session.scheduleNote {
                ScheduleBadge(note: note)
                    .accessibilityFocused(focus, equals: .badge)
            }
        case .manualRating:
            Text("Couldn't grade that one. How did you do?")
                .font(theme.text(.title3))
                .foregroundStyle(theme.textPrimary)
            if let card = session.turns.last?.card {
                Text("Answer: \(card.back)")
                    .foregroundStyle(theme.textMuted)
            }
        default:
            EmptyView()
        }
    }
}

/// The bottom of the screen: whatever the student can do in this phase.
private struct ColdCallTurnControls: View {
    let session: ColdCallSession
    var focus: AccessibilityFocusState<ColdCallFocus?>.Binding
    /// The theme for the answer field. On Index Card's blue screen it stays the normal
    /// white field with dark text.
    var fieldTheme: Theme?
    @State private var typed = ""
    @State private var editingCard: Card?
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 12) {
            switch session.phase {
            case .listening, .waitingToTalk:
                if session.holdToTalk {
                    ListenButton(holdToTalk: true, isListening: session.phase == .listening,
                                 start: { session.beginHold() }, finish: { session.endHold() })
                        .accessibilityFocused(focus, equals: .answer)
                } else {
                    ListenButton(holdToTalk: false, isListening: true,
                                 start: {}, finish: { session.finishAnswer() })
                        .accessibilityFocused(focus, equals: .answer)
                    if theme.isIndexCard {
                        Text("Or pause for 2 seconds.")
                            .font(theme.text(.footnote))
                            .foregroundStyle(theme.textMuted)
                    }
                }
                // Side by side normally, stacked at the largest text sizes so neither is cut off.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        askAnotherWayButton
                        Spacer()
                        Button("Type instead") { session.typeInstead() }
                    }
                    VStack(spacing: 8) {
                        askAnotherWayButton
                        Button("Type instead") { session.typeInstead() }
                    }
                }
                .font(theme.text(.footnote))
            case .typing:
                TextField("Type your answer", text: $typed, axis: .vertical)
                    .themedField()
                    .environment(\.theme, fieldTheme ?? theme)
                    // The blue screen tints everything white, which would hide the caret here.
                    .tint((fieldTheme ?? theme).textAccent)
                    .lineLimit(2...5)
                    .accessibilityLabel("Your answer")
                    .accessibilityFocused(focus, equals: .typing)
                Button {
                    session.submitTyped(typed)
                    typed = ""
                } label: {
                    Text("Submit").font(theme.text(.headline)).frame(maxWidth: .infinity)
                }
                .themedPrimaryButton()
                .controlSize(.large)
                askAnotherWayButton
                    .font(theme.text(.footnote))
            case .manualRating:
                HStack {
                    ForEach(Rating.allCases) { rating in
                        // VoiceOver lands on the first choice, Again.
                        if rating == .again {
                            manualRatingButton(rating)
                                .accessibilityFocused(focus, equals: .rating)
                        } else {
                            manualRatingButton(rating)
                        }
                    }
                }
            case .feedback:
                // Next shows as soon as the professor starts the final feedback, so nobody has
                // to wait it out; tapping it stops the voice. During the feedback before a
                // follow-up it keeps its space but is hidden, since the follow-up comes next.
                // VoiceOver focus only moves here after the voice finishes (see moveFocus).
                if session.canGoToNext {
                    nextButton
                        .accessibilityFocused(focus, equals: .next)
                } else {
                    nextButton.hidden()
                }
                // Fix the card while the answer is fresh. Only the words change, not the schedule.
                if let card = session.turns.last?.card {
                    Button {
                        editingCard = card
                    } label: {
                        Label("Edit card", systemImage: "pencil").frame(maxWidth: .infinity)
                    }
                    .themedSecondaryButton()
                    .controlSize(.regular)
                }
            default:
                EmptyView()
            }
        }
        .sheet(item: $editingCard) { card in
            EditCardSheet(card: card)
        }
    }

    /// One tap asks the same card in new words. Hidden once the card's rewordings are used up.
    @ViewBuilder private var askAnotherWayButton: some View {
        if session.canAskAnotherWay {
            Button {
                session.askAnotherWay()
            } label: {
                Label("Ask it another way", systemImage: "arrow.triangle.2.circlepath")
                    // Wraps at the largest text sizes instead of being cut off.
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityLabel("Ask it another way")
            .accessibilityHint("The professor asks the same question in different words.")
        }
    }

    private var nextButton: some View {
        Button {
            session.next()
        } label: {
            // The last card leads to the summary instead of another question.
            Text(session.currentIndex + 1 >= session.queue.count ? "See results" : "Next question")
                .font(theme.text(.headline)).frame(maxWidth: .infinity)
        }
        .themedPrimaryButton()
        .controlSize(.large)
    }

    private func manualRatingButton(_ rating: Rating) -> some View {
        Button(rating.label) { session.chooseRating(rating) }
            .ratingButton(rating)
            .frame(maxWidth: .infinity)
    }
}

/// One dot per question, filled up to the current one.
private struct ProgressDots: View {
    let total: Int
    let current: Int
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { index in
                Circle()
                    .fill(index <= current ? theme.accent : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Question \(current + 1) of \(total)")
    }
}

/// The big badge under the feedback: when the card comes back, green when right.
private struct ScheduleBadge: View {
    let note: ColdCallSession.ScheduleNote
    @Environment(\.theme) private var theme

    var body: some View {
        // Heights draws a solid tile in the Good or Again rating colors.
        let pair = note.isCorrect ? theme.good : theme.again
        let color: Color = theme.isClassic ? (note.isCorrect ? .green : .red) : pair.foreground
        HStack(spacing: 12) {
            Image(systemName: note.isCorrect ? "checkmark.circle.fill" : "arrow.counterclockwise.circle.fill")
                .font(theme.text(.largeTitle))
                .accessibilityHidden(true)
            Text(note.text)
                .font(theme.text(.title3, weight: .bold))
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(theme.isClassic ? color.opacity(0.15) : pair.background, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(note.isCorrect ? "Correct. \(note.text)" : "Try again soon. \(note.text)")
        .transition(.scale.combined(with: .opacity))
    }
}

/// Green, orange or red label for the verdict.
struct VerdictChip: View {
    let verdict: ColdCallVerdict
    @Environment(\.theme) private var theme

    var body: some View {
        Text(verdict.rawValue.capitalized)
            .font(theme.text(.subheadline, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(theme.isClassic ? color.opacity(0.2) : pair.background, in: .capsule)
            .foregroundStyle(theme.isClassic ? color : pair.foreground)
    }

    /// Heights chips use the rating colors: Good, Hard and Again.
    private var pair: ColorPair {
        switch verdict {
        case .correct: theme.good
        case .partial, .vague: theme.hard
        case .incorrect: theme.again
        }
    }

    private var color: Color {
        switch verdict {
        case .correct: .green
        case .partial, .vague: .orange
        case .incorrect: .red
        }
    }
}

/// After the session: each question, what was said, the verdict and the new schedule.
struct ColdCallSummaryView: View {
    let session: ColdCallSession
    @Environment(\.theme) private var theme

    var body: some View {
        List {
            Section {
                if session.finishedTurns.isEmpty {
                    Text("No questions answered.")
                        .font(theme.text(.title2, weight: .bold))
                } else {
                    Text("\(session.correctCount) of \(session.finishedTurns.count) correct")
                        .font(theme.display(24, relativeTo: .title2, weight: .bold, classic: .app(.title2, weight: .bold)))
                }
                if !session.updatesSchedule {
                    Text("Practice only. Your schedule didn't change.")
                        .foregroundStyle(theme.textMuted)
                }
            }
            .themedRow(.plain)
            ForEach(session.finishedTurns) { turn in
                Section {
                    ColdCallSummaryRow(turn: turn, updatesSchedule: session.updatesSchedule)
                }
                .themedRow(.plain)
            }
        }
        .themedListBackground()
    }
}

private struct ColdCallSummaryRow: View {
    let turn: ColdCallSession.Turn
    let updatesSchedule: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(turn.question)
                .font(theme.display(17, relativeTo: .headline))
                .foregroundStyle(theme.textPrimary)
            Text(turn.transcript.isEmpty ? "(no answer)" : "You said: \(turn.transcript)")
                .foregroundStyle(.secondary)
            if let followUp = turn.followUp {
                Text("Follow-up: \(followUp)").italic()
                if let second = turn.followUpTranscript {
                    Text("You said: \(second.isEmpty ? "(no answer)" : second)")
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                if let verdict = turn.grade?.verdict {
                    VerdictChip(verdict: verdict)
                }
                if let rating = turn.rating {
                    Text(rating.label).font(theme.text(.subheadline, weight: .semibold))
                        .accessibilityLabel("Rated \(rating.label)")
                }
                Spacer()
                if updatesSchedule, let due = turn.nextDue {
                    Text("Next: \(due, format: .dateTime.month().day())")
                        .font(theme.text(.subheadline))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        // One VoiceOver stop per question instead of four.
        .accessibilityElement(children: .combine)
    }
}

extension ColdCallSession {
    /// A session using the choices saved on the Cold Call setup screen, for when Siri
    /// starts a cold call and there is no setup screen.
    static func withSavedSettings(title: String, cards: [Card], store: DeckStore) -> ColdCallSession {
        let defaults = UserDefaults.standard
        let length = defaults.object(forKey: LabsKey.coldCallLength) as? Int ?? 8
        let tone = defaults.string(forKey: LabsKey.coldCallTone).flatMap(ColdCallTone.init(rawValue:)) ?? .supportive
        let updatesSchedule = defaults.object(forKey: LabsKey.coldCallUpdatesSchedule) as? Bool ?? true
        let naturalVoice = ColdCallAccess.naturalVoice(stored: defaults.object(forKey: LabsKey.coldCallNaturalVoice) as? Bool)
        return ColdCallSession(title: title, cards: cards, length: length, tone: tone,
                               // VoiceOver users answer with a double tap, so VoiceOver isn't recorded.
                               holdToTalk: defaults.bool(forKey: LabsKey.coldCallHoldToTalk) || UIAccessibility.isVoiceOverRunning,
                               updatesSchedule: updatesSchedule, store: store,
                               speech: naturalVoice ? NaturalSpeechIO() : SystemSpeechIO())
    }
}

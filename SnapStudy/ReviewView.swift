import SwiftUI

/// Flip-card review session. Cards rated Again go to the back of the queue.
struct ReviewView: View {
    let session: ReviewSession
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme

    @State private var queue: [Card] = []
    @State private var showAnswer = false
    @State private var reviewedCount = 0
    /// Each card once, for "You reviewed N cards" (an Again card is rated twice).
    @State private var reviewedCardIds: Set<String> = []
    @State private var didLoad = false
    /// Heights only: a haptic after each rating, and a gold shimmer after a good one.
    @State private var feedbackCount = 0
    @State private var lastWasSuccess = false
    @State private var shimmerCount = 0
    /// For the review_completed analytics event.
    @State private var againCount = 0
    @State private var didLogCompletion = false
    @State private var flaggingCard: Card?
    @State private var editingCard: Card?

    var body: some View {
        Group {
            if theme.isClassic {
                classicBody
            } else {
                heightsBody
            }
        }
        .onAppear {
            guard !didLoad else { return }
            queue = session.cards
            didLoad = true
        }
        // A finished real session counts toward the guest banner's second appearance.
        .onChange(of: queue.isEmpty) {
            if queue.isEmpty && didLoad && reviewedCount > 0 && !session.isPractice {
                GuestFlow.recordCompletedSession()
                logCompletion()
            }
        }
        // Closing early still counts, as long as at least one card was rated.
        .onDisappear { logCompletion() }
        // Flag a wrong or unhelpful card. An edit keeps its place and schedule in the queue,
        // and a deleted card leaves the queue without counting as reviewed.
        .sheet(item: $flaggingCard) { card in
            FlagCardSheet(card: card, onEdited: { edited in
                if let index = queue.firstIndex(where: { $0.id == edited.id }) { queue[index] = edited }
            }, onDeleted: {
                queue.removeAll { $0.id == card.id }
                resetToQuestion()
            })
        }
        // Fix a typo or a wrong answer without leaving the session. The card keeps its
        // place in the queue and its schedule.
        .sheet(item: $editingCard) { card in
            EditCardSheet(card: card) { edited in
                if let index = queue.firstIndex(where: { $0.id == edited.id }) { queue[index] = edited }
            }
        }
        // A success tap on Good and Easy, a light tap on Again and Hard. Classic stays silent.
        .sensoryFeedback(trigger: feedbackCount) { _, _ in
            theme.isClassic ? nil : (lastWasSuccess ? .success : .impact(weight: .light))
        }
    }

    /// Today's look, unchanged.
    private var classicBody: some View {
        NavigationStack {
            // At the largest text sizes the screen may not fit, so let it scroll.
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    ScrollView { sessionContent }
                } else {
                    sessionContent
                }
            }
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private var sessionContent: some View {
        VStack(spacing: 24) {
            if let card = queue.first {
                ProgressView(value: Double(reviewedCount), total: Double(reviewedCount + queue.count))
                    .accessibilityLabel("Progress")
                    .accessibilityValue("\(reviewedCount) of \(reviewedCount + queue.count) reviewed")

                if session.isPractice {
                    Label("Practice: your schedule won't change", systemImage: "info.circle")
                        .accessibilityElement(children: .combine)
                        .font(theme.text(.footnote))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                FlashcardView(card: card, showAnswer: $showAnswer)
                    .id(card.id)
                    .overlay(alignment: .topTrailing) { cornerButtons(for: card) }

                Spacer()

                if showAnswer {
                    Group {
                        if session.isPractice {
                            practiceButtons(for: card)
                        } else {
                            ratingButtons(for: card)
                        }
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else {
                    Button {
                        showAnswer = true
                    } label: {
                        Text("Show Answer").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            } else if didLoad {
                if session.isPractice {
                    ContentUnavailableView(
                        "Practice done",
                        systemImage: "checkmark.seal.fill",
                        description: Text("You went through every card. Your schedule wasn't changed.")
                    )
                } else {
                    ContentUnavailableView(
                        "Session complete",
                        systemImage: "checkmark.seal.fill",
                        description: Text("You reviewed \(reviewedCardIds.count) \(reviewedCardIds.count == 1 ? "card" : "cards"). Come back when more are due.")
                    )
                }
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
        .padding()
        .animation(.easeInOut(duration: 0.2), value: showAnswer)
    }

    /// The Heights and Index Card looks: a header band in the brand color, the page
    /// color behind, and the themed card.
    private var heightsBody: some View {
        VStack(spacing: 0) {
            HeightsReviewHeader(
                title: session.title,
                position: queue.isEmpty ? nil : (reviewedCount + 1, reviewedCount + queue.count),
                reviewed: reviewedCount,
                onClose: { dismiss() })
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    ScrollView { heightsContent }
                } else if theme.isIndexCard {
                    // A long question and answer can be taller than the screen. Then it
                    // scrolls instead of squeezing the card and cutting the text off.
                    ViewThatFits(in: .vertical) {
                        heightsContent
                        ScrollView { heightsContent }
                    }
                } else {
                    heightsContent
                }
            }
        }
        .background(theme.background.ignoresSafeArea())
    }

    private var heightsContent: some View {
        VStack(spacing: 20) {
            if let card = queue.first {
                if session.isPractice {
                    Label("Practice: your schedule won't change", systemImage: "info.circle")
                        .accessibilityElement(children: .combine)
                        .font(theme.text(.footnote))
                        .foregroundStyle(theme.textMuted)
                }

                Spacer(minLength: 0)

                FlashcardView(card: card, showAnswer: $showAnswer)
                    .id(card.id)
                    .overlay(alignment: .topTrailing) { cornerButtons(for: card) }
                    .overlay {
                        // The gold glint belongs to Heights' gold bar.
                        if theme.isHeights { HeightsShimmer(trigger: shimmerCount) }
                    }

                Spacer(minLength: 0)

                VStack(spacing: 14) {
                    if showAnswer {
                        Group {
                            if session.isPractice {
                                practiceButtons(for: card)
                            } else {
                                ratingButtons(for: card)
                            }
                        }
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    } else {
                        Button {
                            showAnswer = true
                        } label: {
                            // As tall as the rating tiles, so the card doesn't move when they appear.
                            // Index Card's pill adds 13 pt above and below, Heights 14, so both end up 64.
                            Text("Show Answer").frame(maxWidth: .infinity, minHeight: theme.isIndexCard ? 38 : 36)
                        }
                        .themedPrimaryButton()
                    }
                    if theme.isIndexCard {
                        if !session.isPractice {
                            Text("\(store.dueCards().count) due today")
                                .font(theme.text(.subheadline))
                                .foregroundStyle(theme.textMuted)
                        }
                    } else {
                        Text(session.isPractice ? "Keep climbing" : "Keep climbing · \(store.dueCards().count) due today")
                            .font(theme.display(15, relativeTo: .subheadline, weight: .italic))
                            .foregroundStyle(theme.textMuted)
                    }
                }
            } else if didLoad {
                HeightsSessionComplete(
                    title: session.isPractice ? "Practice done" : "Session complete",
                    message: completionMessage,
                    onDone: { dismiss() })
            }
        }
        .padding(20)
        .animation(.easeInOut(duration: 0.2), value: showAnswer)
    }

    private var completionMessage: String {
        session.isPractice
            ? "You went through every card. Your schedule wasn't changed."
            : "You reviewed \(reviewedCardIds.count) \(reviewedCardIds.count == 1 ? "card" : "cards"). Come back when more are due."
    }

    /// One row of four buttons normally, a 2 by 2 grid at the largest text sizes
    /// so the labels don't get squeezed.
    @ViewBuilder
    private func ratingButtons(for card: Card) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Rating.allCases) { rating in
                    ratingButton(rating, for: card)
                }
            }
        } else {
            HStack(spacing: 8) {
                ForEach(Rating.allCases) { rating in
                    ratingButton(rating, for: card)
                }
            }
        }
    }

    private func ratingButton(_ rating: Rating, for card: Card) -> some View {
        let interval = Scheduler.previewLabel(for: card, rating: rating)
        return Button {
            rate(rating, card)
        } label: {
            VStack(spacing: 2) {
                // Heights uses 15 pt bold over 12 pt, as in the mockup.
                Text(rating.label)
                    .font(theme.text(theme.isClassic ? .body : .subheadline, weight: .bold))
                Text(interval)
                    .font(theme.text(theme.isClassic ? .caption2 : .caption))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .ratingButton(rating)
        // VoiceOver reads a full sentence, e.g. "Good. Next review in 1 day."
        .accessibilityLabel("\(rating.label). Next review in \(interval == "10 min" ? "10 minutes" : interval).")
    }

    /// Practice mode has just two choices, and neither one saves anything.
    private func practiceButtons(for card: Card) -> some View {
        HStack(spacing: 8) {
            Button {
                practice(card, gotIt: false)
            } label: {
                Text("Again").bold()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .ratingButton(.again)
            .accessibilityLabel("Again. Show this card again later in practice.")

            Button {
                practice(card, gotIt: true)
            } label: {
                Text("Got It").bold()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .ratingButton(.good)
        }
    }

    private func rate(_ rating: Rating, _ card: Card) {
        let updated = store.record(rating, for: card)
        if rating == .again { againCount += 1 }
        queue.removeFirst()
        if rating == .again {
            queue.append(updated)
        }
        reviewedCount += 1
        if let id = card.id { reviewedCardIds.insert(id) }
        celebrate(success: rating == .good || rating == .easy)
        resetToQuestion()
    }

    /// Like rate, but never calls the store: no schedule change and no review log.
    private func practice(_ card: Card, gotIt: Bool) {
        queue.removeFirst()
        if !gotIt {
            queue.append(card)
        }
        reviewedCount += 1
        if let id = card.id { reviewedCardIds.insert(id) }
        celebrate(success: gotIt)
        resetToQuestion()
    }

    /// Edit (always) and flag (answer side only), together in the card's top-right corner,
    /// clear of the QUESTION label and the question text.
    private func cornerButtons(for card: Card) -> some View {
        HStack(spacing: 0) {
            editButton(for: card)
            flagButton(for: card)
        }
    }

    /// A small pencil, on both sides of the card.
    private func editButton(for card: Card) -> some View {
        Button {
            editingCard = card
        } label: {
            Image(systemName: "pencil")
                .font(theme.text(.body))
                .foregroundStyle(theme.isClassic ? AnyShapeStyle(.secondary) : AnyShapeStyle(theme.textMuted))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Edit this card")
        .padding(.top, theme.isClassic ? 0 : 6)
    }

    /// A small flag in the card's top corner, shown on the answer side.
    @ViewBuilder
    private func flagButton(for card: Card) -> some View {
        if showAnswer {
            Button {
                flaggingCard = card
            } label: {
                Image(systemName: "flag")
                    .font(theme.text(.body))
                    .foregroundStyle(theme.isClassic ? AnyShapeStyle(.secondary) : AnyShapeStyle(theme.textMuted))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Flag this card")
            .padding(.top, theme.isClassic ? 0 : 6)
        }
    }

    /// Logs the session once. Only counts, never card text. Practice sessions rate nothing.
    private func logCompletion() {
        guard !didLogCompletion, !session.isPractice, reviewedCount > 0 else { return }
        didLogCompletion = true
        AnalyticsService.reviewCompleted(cardsReviewed: reviewedCount, againCount: againCount, source: session.source)
    }

    /// Heights only: the haptic, plus the shimmer when the answer was good
    /// (skipped with Reduce Motion on).
    private func celebrate(success: Bool) {
        guard !theme.isClassic else { return }
        lastWasSuccess = success
        feedbackCount += 1
        if success && !reduceMotion {
            shimmerCount += 1
        }
    }

    /// Back to the question side without playing the flip animation.
    private func resetToQuestion() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { showAnswer = false }
    }
}

/// A card that flips in 3D between question and answer. Tap to flip.
/// With Reduce Motion on, it fades between the sides instead.
struct FlashcardView: View {
    let card: Card
    @Binding var showAnswer: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.theme) private var theme

    var body: some View {
        cardSides
            .onTapGesture { showAnswer.toggle() }
        // VoiceOver reads only the side that is showing, never the hidden answer.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showAnswer ? "Answer: \(card.back)" : "Question: \(card.front)")
        .accessibilityHint(showAnswer ? "Double tap to show the question." : "Double tap to show the answer.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { showAnswer.toggle() }
    }

    /// Index Card at the largest text sizes shows only the side that's up, fading between
    /// them, so the question side isn't as tall as a long answer with blank space below.
    @ViewBuilder
    private var cardSides: some View {
        if theme.isIndexCard && dynamicTypeSize.isAccessibilitySize {
            side(showingAnswer: showAnswer)
                .id(showAnswer)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: showAnswer)
        } else {
            // The card is as tall as its longer side. At the largest text sizes, pin the text
            // to the top so a short question doesn't start halfway down the screen.
            ZStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center) {
                side(showingAnswer: false)
                    .opacity(showAnswer ? 0 : 1)
                side(showingAnswer: true)
                    .opacity(showAnswer ? 1 : 0)
                    .rotation3DEffect(.degrees(reduceMotion ? 0 : 180), axis: (x: 0, y: 1, z: 0))
            }
            .rotation3DEffect(.degrees(showAnswer && !reduceMotion ? 180 : 0), axis: (x: 0, y: 1, z: 0))
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45), value: showAnswer)
        }
    }

    /// Classic shows one label and text per side. Heights repeats the question
    /// above the answer on the back, as in the mockup.
    @ViewBuilder
    private func side(showingAnswer: Bool) -> some View {
        if theme.isClassic {
            if showingAnswer {
                face(label: "ANSWER", text: card.back)
            } else {
                face(label: "QUESTION", text: card.front)
            }
        } else if theme.isIndexCard {
            IndexCardFace(card: card, showsAnswer: showingAnswer)
        } else {
            HeightsCardFace(card: card, showsAnswer: showingAnswer)
        }
    }

    private func face(label: String, text: String) -> some View {
        VStack(spacing: 16) {
            Text(label)
                .font(theme.text(.caption, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(text)
                .font(theme.text(.title3))
                .multilineTextAlignment(.center)
        }
        // Less padding at the largest text sizes, so long words aren't broken across lines.
        .padding(dynamicTypeSize.isAccessibilitySize ? 16 : 28)
        .frame(maxWidth: .infinity, minHeight: 300)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(.secondarySystemBackground))
                .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
        )
    }
}

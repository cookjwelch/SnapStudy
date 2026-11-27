import SwiftUI

/// Flip-card review session. Cards rated Again go to the back of the queue.
struct ReviewView: View {
    let session: ReviewSession
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var queue: [Card] = []
    @State private var showAnswer = false
    @State private var reviewedCount = 0
    @State private var didLoad = false

    var body: some View {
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
            .onAppear {
                guard !didLoad else { return }
                queue = session.cards
                didLoad = true
            }
        }
    }

    private var sessionContent: some View {
        VStack(spacing: 24) {
            if let card = queue.first {
                ProgressView(value: Double(reviewedCount), total: Double(reviewedCount + queue.count))

                if session.isPractice {
                    Label("Practice: your schedule won't change", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                FlashcardView(card: card, showAnswer: $showAnswer)
                    .id(card.id)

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
                        description: Text("You reviewed \(reviewedCount) \(reviewedCount == 1 ? "card" : "cards"). Come back when more are due.")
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
                Text(rating.label).bold()
                Text(interval)
                    .font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(rating.color)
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
            .tint(.red)
            .accessibilityLabel("Again. Show this card again later in practice.")

            Button {
                practice(card, gotIt: true)
            } label: {
                Text("Got It").bold()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .tint(.green)
        }
        .buttonStyle(.bordered)
    }

    private func rate(_ rating: Rating, _ card: Card) {
        let updated = store.record(rating, for: card)
        queue.removeFirst()
        if rating == .again {
            queue.append(updated)
        }
        reviewedCount += 1
        resetToQuestion()
    }

    /// Like rate, but never calls the store: no schedule change and no review log.
    private func practice(_ card: Card, gotIt: Bool) {
        queue.removeFirst()
        if !gotIt {
            queue.append(card)
        }
        reviewedCount += 1
        resetToQuestion()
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

    var body: some View {
        // The card is as tall as its longer side. At the largest text sizes, pin the text
        // to the top so a short question doesn't start halfway down the screen.
        ZStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center) {
            face(label: "QUESTION", text: card.front)
                .opacity(showAnswer ? 0 : 1)
            face(label: "ANSWER", text: card.back)
                .opacity(showAnswer ? 1 : 0)
                .rotation3DEffect(.degrees(reduceMotion ? 0 : 180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(showAnswer && !reduceMotion ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45), value: showAnswer)
        .onTapGesture { showAnswer.toggle() }
        // VoiceOver reads only the side that is showing, never the hidden answer.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showAnswer ? "Answer: \(card.back)" : "Question: \(card.front)")
        .accessibilityHint(showAnswer ? "Double tap to show the question." : "Double tap to show the answer.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { showAnswer.toggle() }
    }

    private func face(label: String, text: String) -> some View {
        VStack(spacing: 16) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(text)
                .font(.title3)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity, minHeight: 300)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(.secondarySystemBackground))
                .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
        )
    }
}

extension Rating {
    var color: Color {
        switch self {
        case .again: .red
        case .hard: .orange
        case .good: .green
        case .easy: .blue
        }
    }
}

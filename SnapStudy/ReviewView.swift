import SwiftUI

/// Flip-card review session. Cards rated Again go to the back of the queue.
struct ReviewView: View {
    let session: ReviewSession
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var queue: [Card] = []
    @State private var showAnswer = false
    @State private var reviewedCount = 0
    @State private var didLoad = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let card = queue.first {
                    ProgressView(value: Double(reviewedCount), total: Double(reviewedCount + queue.count))

                    Spacer()

                    FlashcardView(card: card, showAnswer: $showAnswer)
                        .id(card.id)

                    Spacer()

                    if showAnswer {
                        ratingButtons(for: card)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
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
                    ContentUnavailableView(
                        "Session complete",
                        systemImage: "checkmark.seal.fill",
                        description: Text("You reviewed \(reviewedCount) \(reviewedCount == 1 ? "card" : "cards"). Come back when more are due.")
                    )
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            }
            .padding()
            .animation(.easeInOut(duration: 0.2), value: showAnswer)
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

    private func ratingButtons(for card: Card) -> some View {
        HStack(spacing: 8) {
            ForEach(Rating.allCases) { rating in
                Button {
                    rate(rating, card)
                } label: {
                    VStack(spacing: 2) {
                        Text(rating.label).bold()
                        Text(Scheduler.previewLabel(for: card, rating: rating))
                            .font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(rating.color)
            }
        }
    }

    private func rate(_ rating: Rating, _ card: Card) {
        let updated = store.record(rating, for: card)
        queue.removeFirst()
        if rating == .again {
            queue.append(updated)
        }
        reviewedCount += 1

        // Reset to the question side without playing the flip animation.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { showAnswer = false }
    }
}

/// A card that flips in 3D between question and answer. Tap to flip.
struct FlashcardView: View {
    let card: Card
    @Binding var showAnswer: Bool

    var body: some View {
        ZStack {
            face(label: "QUESTION", text: card.front)
                .opacity(showAnswer ? 0 : 1)
            face(label: "ANSWER", text: card.back)
                .opacity(showAnswer ? 1 : 0)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(showAnswer ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .animation(.spring(duration: 0.45), value: showAnswer)
        .onTapGesture { showAnswer.toggle() }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Double tap to flip")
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

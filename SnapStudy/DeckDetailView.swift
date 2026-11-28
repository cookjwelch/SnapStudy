import SwiftUI

struct DeckDetailView: View {
    let deck: Deck
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var session: ReviewSession?
    @State private var confirmDelete = false
    @State private var isDeleting = false
    @State private var deleteError: String?
    @State private var showColdCall = false
    @State private var flaggingCard: Card?
    @AppStorage(LabsKey.coldCall) private var coldCallEnabled = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.theme) private var theme

    /// The three stage tiles sit in a row normally and stack at the largest text sizes.
    private var tileLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
    }

    var body: some View {
        let cards = store.cards(in: deck)
        let due = store.dueCards(in: deck)

        List {
            Section {
                tileLayout {
                    ForEach(Card.Stage.allCases, id: \.self) { stage in
                        StatTile(title: stage.rawValue, value: store.count(stage, in: deck), stage: stage)
                    }
                }
                .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                .listRowSeparator(.hidden)
                .themedRow(.clear)

                Button {
                    session = ReviewSession(title: deck.title, cards: due)
                } label: {
                    let title = due.isEmpty ? "Nothing due right now" : "Study \(due.count) Due"
                    // At the largest text sizes the icon pushes the wrapped text off the edge,
                    // so show the words only.
                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            Text(title).multilineTextAlignment(.center)
                        } else {
                            Label(title, systemImage: "rectangle.stack")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .themedPrimaryButton()
                .controlSize(.large)
                .disabled(due.isEmpty)
                .themedRow(.clear)

                // Quiz every card, due or not, in random order. Nothing is saved.
                Button {
                    session = ReviewSession(title: "Practice: \(deck.title)", cards: cards.shuffled(), isPractice: true)
                } label: {
                    Text("Practice All Cards")
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }
                .themedSecondaryButton()
                .controlSize(.large)
                .disabled(cards.isEmpty)
                .themedRow(.clear)

                // Labs: a professor quizzes you out loud on this deck.
                if ColdCallAccess.isAvailable(labsFlag: coldCallEnabled, voiceOverOn: voiceOverOn) {
                    Button {
                        showColdCall = true
                    } label: {
                        Label("Cold Call", systemImage: "mic.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .themedSecondaryButton()
                    .controlSize(.large)
                    .disabled(cards.isEmpty)
                    .themedRow(.clear)
                }
            }

            Section {
                if cards.isEmpty {
                    Text("No cards left in this deck.")
                        .foregroundStyle(theme.textMuted)
                        .themedRow()
                }
                ForEach(cards) { card in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.front)
                            .font(theme.display(17, relativeTo: .headline))
                            .foregroundStyle(theme.textPrimary)
                        Text(card.back).foregroundStyle(theme.textSecondary)
                        HStack(spacing: 6) {
                            Text(dueText(for: card))
                                .font(theme.text(.caption))
                                .foregroundStyle(card.isDue ? theme.dueText : theme.textMuted)
                            if card.flaggedAt != nil {
                                Image(systemName: "flag.fill")
                                    .font(theme.text(.caption))
                                    .foregroundStyle(theme.textMuted)
                                    .accessibilityLabel("Flagged")
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    // One VoiceOver stop per card: question, answer and when it's due.
                    .accessibilityElement(children: .combine)
                    .themedRow()
                    // Leading edge, so it doesn't fight with swipe to delete on the trailing edge.
                    .swipeActions(edge: .leading) {
                        Button("Flag card", systemImage: "flag") { flaggingCard = card }
                            .tint(.orange)
                    }
                }
                .onDelete { offsets in
                    for index in offsets { store.delete(cards[index]) }
                }
            } header: {
                // A heading, so the VoiceOver rotor can jump straight to the cards.
                Text("Cards").accessibilityAddTraits(.isHeader)
            }
        }
        .themedListBackground()
        .navigationTitle(deck.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("Delete Deck", systemImage: "trash", role: .destructive) {
                    confirmDelete = true
                }
            } label: {
                Label("Deck Options", systemImage: "ellipsis.circle")
            }
        }
        .confirmationDialog("Delete \"\(deck.title)\" and all its cards?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { await deleteDeck() }
            }
        }
        .fullScreenCover(item: $session) { session in
            ReviewView(session: session)
        }
        .sheet(item: $flaggingCard) { card in
            FlagCardSheet(card: card)
        }
        .sheet(isPresented: $showColdCall) {
            ColdCallSetupView(title: deck.title, cards: cards)
        }
        .disabled(isDeleting)
        .overlay {
            if isDeleting {
                ProgressView("Deleting…")
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .alert("Couldn't delete the deck", isPresented: showDeleteError) {
            Button("OK") {}
        } message: {
            Text(deleteError ?? "")
        }
    }

    /// Closes the screen only if the delete really worked.
    private func deleteDeck() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await store.delete(deck)
            dismiss()
        } catch {
            print("😡 ERROR: \(error.localizedDescription) deleting deck \(deck.title)")
            deleteError = error.localizedDescription
        }
    }

    private var showDeleteError: Binding<Bool> {
        Binding {
            deleteError != nil
        } set: { isShowing in
            if !isShowing { deleteError = nil }
        }
    }

    /// Counts calendar days, not hours. The scheduler makes cards due at the start of
    /// a day, so a card due tomorrow at midnight reads "Due tomorrow", not "in 5 hours".
    private func dueText(for card: Card) -> String {
        if card.isDue { return "Due now" }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let dueDay = calendar.startOfDay(for: card.dueDate)
        let days = calendar.dateComponents([.day], from: today, to: dueDay).day ?? 0
        switch days {
        case 0:
            // Cards rated Again come back later today, e.g. "Due in 9 minutes".
            return "Due \(card.dueDate.formatted(.relative(presentation: .named)))"
        case 1:
            return "Due tomorrow"
        default:
            return "Due in \(days) days"
        }
    }
}

struct StatTile: View {
    let title: String
    let value: Int
    let stage: Card.Stage
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(theme.display(26, relativeTo: .title2, weight: .bold, classic: .app(.title2, weight: .bold)))
                .foregroundStyle(theme.textPrimary)
                .contentTransition(.numericText())
            Text(title)
                .font(theme.text(.caption))
                .foregroundStyle(theme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background {
            if theme.isClassic {
                RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.5))
            } else {
                // A white card with a bar in the stage color. The number stays dark
                // because the lighter stage colors are too faint to read as text.
                RoundedRectangle(cornerRadius: theme.cardRadius)
                    .fill(theme.surface)
                    .overlay(alignment: .top) {
                        Rectangle().fill(theme.color(for: stage)).frame(height: 5)
                    }
                    .clipShape(.rect(cornerRadius: theme.cardRadius))
                    .overlay(RoundedRectangle(cornerRadius: theme.cardRadius).strokeBorder(theme.surfaceBorder, lineWidth: 1))
            }
        }
        // VoiceOver reads the number and caption together, e.g. "4, New".
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

/// Flag a wrong or unhelpful card, then fix it on the spot: edit it, delete it, or keep it.
struct FlagCardSheet: View {
    let card: Card
    /// Called with the edited card, so an open review session can update its copy.
    var onEdited: (Card) -> Void = { _ in }
    /// Called after the card is deleted, so an open review session can drop it.
    var onDeleted: () -> Void = {}

    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    private enum Step {
        case choosing
        case fixing
        case editing
    }

    @State private var step = Step.choosing
    @State private var reason: FlagReason?
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var confirmDelete = false
    @State private var front = ""
    @State private var back = ""

    var body: some View {
        NavigationStack {
            Form {
                // At the top, so it's visible even at the sheet's half height.
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(theme.error) }
                        .themedRow(.plain)
                }
                switch step {
                case .choosing: choosing
                case .fixing: fixing
                case .editing: editing
                }
            }
            .themedListBackground()
            .navigationTitle("Flag Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == .choosing ? "Cancel" : "Close") { dismiss() }
                        .disabled(isSending)
                }
            }
            .confirmationDialog("Delete this card?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete card", role: .destructive) {
                    store.delete(card)
                    onDeleted()
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Steps

    @ViewBuilder
    private var choosing: some View {
        Section {
            ForEach(FlagReason.allCases) { option in
                Button {
                    reason = option
                } label: {
                    HStack {
                        Text(option.title).foregroundStyle(theme.textPrimary)
                        Spacer()
                        if reason == option {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
                .accessibilityAddTraits(reason == option ? .isSelected : [])
            }
        } header: {
            Text("What's wrong with it?")
        } footer: {
            Text("This sends the card's text to the developer to help improve card quality.")
        }
        .themedRow(.plain)

        Section {
            Button {
                Task { await send() }
            } label: {
                HStack {
                    Text("Send")
                    if isSending { ProgressView() }
                }
                .frame(maxWidth: .infinity)
            }
            .disabled(reason == nil || isSending)
        }
        .themedRow(.plain)
    }

    @ViewBuilder
    private var fixing: some View {
        Section {
            Text("Thanks, that helps. Want to fix this card?")
                .foregroundStyle(theme.textPrimary)
            Button("Edit card") {
                front = card.front
                back = card.back
                step = .editing
            }
            Button("Delete card", role: .destructive) { confirmDelete = true }
            Button("Keep it") { dismiss() }
        }
        .themedRow(.plain)
    }

    @ViewBuilder
    private var editing: some View {
        Section("Question") {
            TextField("Question", text: $front, axis: .vertical)
        }
        .themedRow(.plain)
        Section("Answer") {
            TextField("Answer", text: $back, axis: .vertical)
        }
        .themedRow(.plain)
        Section {
            Button("Save changes") {
                // Only the words change. The schedule stays exactly as it was.
                var edited = store.cards.first { $0.id == card.id } ?? card
                // A new question makes the old Cold Call wordings out of date.
                if edited.front != front { edited.recentQuestions = nil }
                edited.front = front
                edited.back = back
                store.save(edited)
                onEdited(edited)
                dismiss()
            }
            .disabled(front.trimmingCharacters(in: .whitespaces).isEmpty
                      || back.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .themedRow(.plain)
    }

    private func send() async {
        guard let reason else { return }
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            try await store.flag(card, reason: reason)
            step = .fixing
        } catch {
            print("😡 ERROR: \(error.localizedDescription) flagging a card")
            errorMessage = "Couldn't send the flag right now. Please try again in a moment."
        }
    }
}

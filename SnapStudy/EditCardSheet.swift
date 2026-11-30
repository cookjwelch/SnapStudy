import SwiftUI

/// Edit a card's question and answer without leaving a study session.
/// Only the words change. The schedule stays exactly as it was.
struct EditCardSheet: View {
    let card: Card
    /// Called with the saved card, so an open session can update its own copy.
    var onSaved: (Card) -> Void = { _ in }

    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var front: String
    @State private var back: String

    init(card: Card, onSaved: @escaping (Card) -> Void = { _ in }) {
        self.card = card
        self.onSaved = onSaved
        _front = State(initialValue: card.front)
        _back = State(initialValue: card.back)
    }

    private var canSave: Bool {
        !front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Question") {
                    TextField("Question", text: $front, axis: .vertical)
                }
                .themedRow(.plain)
                Section("Answer") {
                    TextField("Answer", text: $back, axis: .vertical)
                }
                .themedRow(.plain)
            }
            .themedListBackground()
            .navigationTitle("Edit Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        // Start from the newest copy in the store, so a schedule that changed while this
        // sheet was open (a rating, the widget) is never overwritten by an older copy.
        var edited = store.cards.first { $0.id == card.id } ?? card
        // A new question makes the old Cold Call wordings out of date.
        if edited.front != front { edited.recentQuestions = nil }
        edited.front = front
        edited.back = back
        store.save(edited)
        onSaved(edited)
        dismiss()
    }
}

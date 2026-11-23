import SwiftUI

struct DeckDetailView: View {
    let deck: Deck
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var session: ReviewSession?
    @State private var confirmDelete = false

    var body: some View {
        let cards = store.cards(in: deck)
        let due = store.dueCards(in: deck)

        List {
            Section {
                HStack {
                    ForEach(Card.Stage.allCases, id: \.self) { stage in
                        StatTile(title: stage.rawValue, value: store.count(stage, in: deck))
                    }
                }
                .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))

                Button {
                    session = ReviewSession(title: deck.title, cards: due)
                } label: {
                    Label(
                        due.isEmpty ? "Nothing due right now" : "Study \(due.count) Due",
                        systemImage: "rectangle.stack"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(due.isEmpty)
            }

            Section("Cards") {
                ForEach(cards) { card in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.front).font(.headline)
                        Text(card.back).foregroundStyle(.secondary)
                        Text(card.isDue ? "Due now" : "Due \(card.dueDate.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(card.isDue ? .orange : .secondary)
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { offsets in
                    for index in offsets { store.delete(cards[index]) }
                }
            }
        }
        .navigationTitle(deck.title)
        .toolbar {
            Menu {
                Button("Delete Deck", systemImage: "trash", role: .destructive) {
                    confirmDelete = true
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .confirmationDialog("Delete \"\(deck.title)\" and all its cards?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    try? await store.delete(deck)
                    dismiss()
                }
            }
        }
        .fullScreenCover(item: $session) { session in
            ReviewView(session: session)
        }
    }
}

struct StatTile: View {
    let title: String
    let value: Int

    var body: some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.title2.bold())
                .contentTransition(.numericText())
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

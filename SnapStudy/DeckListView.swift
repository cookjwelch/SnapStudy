import SwiftUI

/// A set of cards to review, presented full screen.
struct ReviewSession: Identifiable {
    let id = UUID()
    let title: String
    let cards: [Card]
    /// Practice quizzes cards without saving ratings, so schedules and stats don't change.
    var isPractice = false
}

/// Home screen: today's due count plus every deck.
struct DeckListView: View {
    @Environment(DeckStore.self) private var store
    @Environment(AuthService.self) private var auth
    @State private var showNewDeck = false
    @State private var showStats = false
    @State private var showReminders = false
    @State private var showSettings = false
    @State private var showConceptMap = false
    @State private var session: ReviewSession?
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DueBanner(count: store.dueCards().count) {
                        session = ReviewSession(title: "All Decks", cards: store.dueCards())
                    }
                }

                Section("Decks") {
                    if !store.hasLoadedDecks {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Loading your decks…")
                                .foregroundStyle(.secondary)
                        }
                    } else if store.decks.isEmpty {
                        Text("No decks yet. Tap + to scan your first page.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.decks) { deck in
                        NavigationLink(value: deck) {
                            DeckRow(
                                deck: deck,
                                total: store.cards(in: deck).count,
                                due: store.dueCards(in: deck).count
                            )
                        }
                    }
                }
            }
            .navigationTitle("SnapStudy")
            .navigationDestination(for: Deck.self) { deck in
                DeckDetailView(deck: deck)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showNewDeck = true
                    } label: {
                        Label("New Deck", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Stats", systemImage: "chart.bar") {
                        showStats = true
                    }
                }
                // Labs: only visible when the Concept Map flag is on.
                if conceptMapEnabled {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Map", systemImage: "point.3.connected.trianglepath.dotted") {
                            showConceptMap = true
                        }
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Settings…", systemImage: "gear") { showSettings = true }
                        Button("Reminders…", systemImage: "bell") { showReminders = true }
                        Button("Sign Out", role: .destructive) { auth.signOut() }
                    } label: {
                        Label("Account", systemImage: "person.crop.circle")
                    }
                }
            }
            .sheet(isPresented: $showNewDeck) {
                NewDeckView()
            }
            .sheet(isPresented: $showStats) {
                StatsView()
            }
            .sheet(isPresented: $showReminders) {
                ReminderSettingsView()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .fullScreenCover(isPresented: $showConceptMap) {
                ConceptMapView()
            }
            .fullScreenCover(item: $session) { session in
                ReviewView(session: session)
            }
            // DeckStore saves Firestore errors here; this is where the user sees them.
            .alert("Something went wrong", isPresented: showStoreError) {
                Button("OK") {}
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }

    /// True while DeckStore has an error to show. Dismissing the alert clears it.
    private var showStoreError: Binding<Bool> {
        Binding {
            store.errorMessage != nil
        } set: { isShowing in
            if !isShowing { store.errorMessage = nil }
        }
    }
}

struct DueBanner: View {
    let count: Int
    let onStart: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Side by side normally, stacked at the largest text sizes.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout())
    }

    var body: some View {
        if count == 0 {
            Label("All caught up for today", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .padding(.vertical, 8)
                // Without this, VoiceOver reads the checkmark icon as "Selected".
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("All caught up for today")
        } else {
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(count)")
                        // A text style (not a fixed size) so it grows with Dynamic Type.
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text(count == 1 ? "card due today" : "cards due today")
                        .foregroundStyle(.secondary)
                }
                // Read as one phrase: "4, cards due today".
                .accessibilityElement(children: .combine)
                Spacer()
                Button("Start Review", action: onStart)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .padding(.vertical, 8)
        }
    }
}

struct DeckRow: View {
    let deck: Deck
    let total: Int
    let due: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At the largest text sizes the "due" badge moves under the title,
    /// so a long title gets the full row width instead of a narrow column.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout())
    }

    var body: some View {
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(deck.title).font(.headline)
                Text("\(total) cards")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if due > 0 {
                Text("\(due) due")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.orange.opacity(0.2), in: Capsule())
                    .foregroundStyle(.orange)
            }
        }
        // VoiceOver reads the row as one sentence: "Porter's Five Forces, 4 cards, 2 due".
        .accessibilityElement(children: .combine)
    }
}

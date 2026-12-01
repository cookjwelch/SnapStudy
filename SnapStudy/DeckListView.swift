import SwiftUI

/// A set of cards to review, presented full screen.
struct ReviewSession: Identifiable {
    let id = UUID()
    let title: String
    let cards: [Card]
    /// Practice quizzes cards without saving ratings, so schedules and stats don't change.
    var isPractice = false
    /// Where the session came from, for the review_completed analytics event.
    var source: ReviewSource = .app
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
    @State private var showCreateAccount = false
    @State private var showHomeColdCall = false
    @State private var confirmGuestSignOut = false
    @AppStorage(GuestFlow.dismissalsKey) private var bannerDismissals = 0
    @AppStorage(GuestFlow.sessionsKey) private var completedSessions = 0
    @State private var session: ReviewSession?
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Which look the navigation bar was built for. See the note on `.id` below.
    @State private var barBuiltForClassic = true

    var body: some View {
        NavigationStack {
            List {
                // Heights shows the due count in the maroon band above the list instead.
                if theme.isClassic {
                    Section {
                        DueBanner(count: store.dueCards().count, onStart: startReview)
                    }
                } else if dynamicTypeSize.isAccessibilitySize {
                    // At the largest text sizes the band would fill the screen, so it
                    // scrolls with the list instead of staying pinned on top.
                    Section {
                        Group {
                            if theme.isIndexCard {
                                IndexCardDueBand(count: store.dueCards().count, canColdCall: !store.cards.isEmpty,
                                                 onStart: startReview, onColdCall: { showHomeColdCall = true })
                            } else {
                                HeightsDueBand(count: store.dueCards().count, onStart: startReview)
                            }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }

                if GuestFlow.shouldShowBanner(isGuest: auth.isAnonymous, deckCount: store.decks.count,
                                              completedSessions: completedSessions, dismissals: bannerDismissals) {
                    Section {
                        GuestBanner(onCreate: { showCreateAccount = true },
                                    onDismiss: { bannerDismissals += 1 })
                            .themedRow()
                    }
                }

                // Cold Call straight from home, a couple of swipes after launch. Due cards
                // come first, then the weakest ones. Index Card has it in the due card instead.
                if !store.cards.isEmpty && !theme.isIndexCard {
                    Section {
                        Button {
                            showHomeColdCall = true
                        } label: {
                            Label("Cold call all decks", systemImage: "mic.fill")
                        }
                        .accessibilityHint("A professor asks you questions out loud and grades your spoken answers.")
                        .themedRow()
                    }
                }

                Section {
                    if !store.hasLoadedDecks {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Loading your decks…")
                                .foregroundStyle(theme.textMuted)
                        }
                        .themedRow()
                    } else if store.decks.isEmpty {
                        Text(theme.isIndexCard && !dynamicTypeSize.isAccessibilitySize
                             ? "No decks yet. Tap the blue scan button to add your first page."
                             : "No decks yet. Tap + to scan your first page.")
                            .foregroundStyle(theme.textMuted)
                            .themedRow()
                    }
                    ForEach(store.decks) { deck in
                        if theme.isIndexCard {
                            // Each deck is a small card stack, with no chevron.
                            NavigationLink(value: deck) {
                                DeckCard(title: deck.title, cardCount: store.cards(in: deck).count,
                                         dueCount: store.dueCards(in: deck).count)
                            }
                            .navigationLinkIndicatorVisibility(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            .themedRow(.clear)
                        } else {
                            NavigationLink(value: deck) {
                                DeckRow(
                                    deck: deck,
                                    total: store.cards(in: deck).count,
                                    due: store.dueCards(in: deck).count
                                )
                            }
                            .themedRow()
                        }
                    }
                } header: {
                    // A heading, so the VoiceOver rotor can jump straight to the decks.
                    if theme.isIndexCard {
                        IndexCardLabel("YOUR DECKS")
                    } else {
                        Text("Decks").accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .themedListBackground()
            // Room at the bottom so the Scan button never covers the last deck's badge.
            .contentMargins(.bottom, theme.isIndexCard ? 96 : 0, for: .scrollContent)
            // Index Card: the floating Scan button replaces the + in the toolbar.
            .overlay(alignment: .bottomTrailing) {
                // At the largest text sizes a floating button would cover the content,
                // so New Deck goes back in the toolbar instead.
                if theme.isIndexCard && !dynamicTypeSize.isAccessibilitySize {
                    ScanButton { showNewDeck = true }
                        .padding(20)
                }
            }
            .modifier(HeightsHomeBand(count: store.dueCards().count, onStart: startReview,
                                      pinned: !dynamicTypeSize.isAccessibilitySize))
            .modifier(IndexCardHomeBand(count: store.dueCards().count, canColdCall: !store.cards.isEmpty,
                                        onStart: startReview, onColdCall: { showHomeColdCall = true },
                                        pinned: !dynamicTypeSize.isAccessibilitySize))
            // Index Card shows "Today" in the band, so the bar's own title stays hidden.
            // It is still the back button's label on the deck screen.
            .navigationTitle("SnapStudy")
            .navigationDestination(for: Deck.self) { deck in
                DeckDetailView(deck: deck)
            }
            .toolbar {
                if theme.isIndexCard {
                    ToolbarItem(placement: .principal) {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                    }
                }
                if !theme.isIndexCard || dynamicTypeSize.isAccessibilitySize {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showNewDeck = true
                        } label: {
                            Label("New Deck", systemImage: "plus")
                        }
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
                        if auth.isAnonymous {
                            Button("Create Account…", systemImage: "person.badge.plus") { showCreateAccount = true }
                            Button("Sign Out…", role: .destructive) { confirmGuestSignOut = true }
                        } else {
                            Button("Sign Out", role: .destructive) { auth.signOut() }
                        }
                    } label: {
                        Label("Account", systemImage: "person.crop.circle")
                            .accessibilityHint("Settings, reminders and sign out")
                    }
                }
            }
            .sheet(isPresented: $showCreateAccount) {
                CreateAccountView()
            }
            .sheet(isPresented: $showHomeColdCall) {
                ColdCallSetupView(title: "All Decks", cards: store.cards)
            }
            // A guest's decks live only on this account, so signing out loses them.
            .confirmationDialog("Guest decks will be lost. Create an account first?",
                                isPresented: $confirmGuestSignOut, titleVisibility: .visible) {
                Button("Create Account") { showCreateAccount = true }
                Button("Sign Out Anyway", role: .destructive) { auth.signOut() }
                Button("Cancel", role: .cancel) {}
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
        // Classic uses a large title and Heights a small one. The navigation bar keeps
        // its old height after a live switch and covers the band, so it is rebuilt,
        // once the Settings sheet closes so the sheet itself stays open while choosing.
        .id(barBuiltForClassic)
        .onAppear { barBuiltForClassic = theme.isClassic }
        .onChange(of: showSettings) {
            if !showSettings { barBuiltForClassic = theme.isClassic }
        }
    }

    private func startReview() {
        session = ReviewSession(title: "All Decks", cards: store.dueCards())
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
                        .font(.app(.largeTitle, weight: .bold))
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
    @Environment(\.theme) private var theme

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
                Text(deck.title)
                    .font(theme.display(19, relativeTo: .headline))
                    .foregroundStyle(theme.textPrimary)
                Text(total == 1 ? "1 card" : "\(total) cards")
                    .font(theme.text(.subheadline))
                    .foregroundStyle(theme.textMuted)
            }
            Spacer()
            if due > 0 {
                Text("\(due) due")
                    .font(theme.text(.caption, weight: .bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(theme.highlight.background, in: Capsule())
                    .foregroundStyle(theme.highlight.foreground)
            }
        }
        // VoiceOver reads the row as one sentence: "Porter's Five Forces, 4 cards, 2 due".
        .accessibilityElement(children: .combine)
    }
}

/// Heights only: the maroon band under the navigation bar with the due count in
/// big gold numerals and a gold Start Review button. Classic leaves the list as is.
struct HeightsHomeBand: ViewModifier {
    let count: Int
    let onStart: () -> Void
    /// False at the largest text sizes, where the band scrolls inside the list.
    var pinned = true
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        if !theme.isHeights {
            content
        } else {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    if pinned {
                        HeightsDueBand(count: count, onStart: onStart)
                    }
                }
                // The navigation bar turns maroon too, so the band reads as one piece.
                // A small inline title, because the large one was hidden behind the band.
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(theme.headerBackground, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

struct HeightsDueBand: View {
    let count: Int
    let onStart: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Side by side normally, stacked at the largest text sizes.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .bottom))
    }

    var body: some View {
        Group {
            if count == 0 {
                Label("All caught up for today", systemImage: "checkmark.circle.fill")
                    .font(theme.text(.headline))
                    .foregroundStyle(theme.accentOnPrimary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("All caught up for today")
            } else {
                layout {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(count)")
                            .font(theme.display(56, relativeTo: .largeTitle, weight: .bold))
                            .foregroundStyle(theme.accentOnPrimary)
                            .contentTransition(.numericText())
                        Text(count == 1 ? "card due today" : "cards due today")
                            .foregroundStyle(theme.textOnHeader)
                    }
                    // Read as one phrase: "4, cards due today".
                    .accessibilityElement(children: .combine)
                    Spacer()
                    Button("Start Review", action: onStart)
                        .themedGoldButton()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 20)
        .background(theme.headerBackground)
    }
}

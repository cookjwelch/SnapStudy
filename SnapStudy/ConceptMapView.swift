import SwiftUI

/// The Concept Map screen (Labs). Loads the saved map, or builds one with AI,
/// and shows it as an interactive graph colored by mastery.
struct ConceptMapView: View {
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false

    enum Phase: Equatable {
        case loading
        case needsBuild
        case notEnoughMaterial
        case building(String)
        case failed(String)
        case ready
    }

    @State private var phase: Phase = .loading
    @State private var map: ConceptMap?
    @State private var selectedId: String?
    @State private var showList = false
    /// nil shows every deck; otherwise only the chosen decks stay bright.
    @State private var deckFilter: Set<String>?
    @State private var crossCourseOnly = false

    var body: some View {
        NavigationStack {
            content
                .themedPage()
                .navigationTitle("Concept Map")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                    if phase == .ready {
                        // Map or List. The list is the accessible view and a demo fallback.
                        ToolbarItem(placement: .principal) {
                            Picker("View", selection: $showList) {
                                Text("Map").tag(false)
                                Text("List").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Button("Rebuild", systemImage: "arrow.clockwise") {
                                Task { await build() }
                            }
                        }
                    }
                }
        }
        .task { await load() }
        // Rule 2: turning the Labs flag off closes the map. The saved map is kept.
        .onChange(of: conceptMapEnabled) { _, enabled in
            if !enabled { dismiss() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            ProgressView("Loading your map…")
        case .needsBuild:
            ContentUnavailableView {
                Label("No map yet", systemImage: "point.3.connected.trianglepath.dotted")
            } description: {
                Text("SnapStudy reads your decks and finds how the ideas connect, including across courses.")
            } actions: {
                Button("Build my map") { Task { await build() } }
                    .buttonStyle(.borderedProminent)
            }
        case .notEnoughMaterial:
            ContentUnavailableView(
                "Not enough material yet",
                systemImage: "square.stack.3d.up",
                description: Text(ConceptMapError.notEnoughMaterial.localizedDescription)
            )
        case .building(let message):
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text(message)
                    .font(theme.text(.headline))
                Text("This can take up to a minute.")
                    .font(theme.text(.footnote))
                    .foregroundStyle(.secondary)
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't build the map", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await build() } }
                    .buttonStyle(.borderedProminent)
                if map != nil {
                    Button("Show previous map") { phase = .ready }
                }
            }
        case .ready:
            if let map {
                readyView(map)
            }
        }
    }

    // MARK: - The map, its filters and its sheet

    private func readyView(_ map: ConceptMap) -> some View {
        VStack(spacing: 0) {
            if ConceptMapQueries.isStale(map, decks: store.decks, cards: store.cards) {
                staleBanner
            }
            ConceptMapFilterBar(
                decks: mapDecks(map),
                deckFilter: $deckFilter,
                crossCourseOnly: $crossCourseOnly
            )
            if showList {
                ConceptListView(map: map, cardsById: cardsById, deckTitles: deckTitles,
                                deckFilter: deckFilter, selectedId: $selectedId)
            } else {
                ConceptMapCanvas(map: map, cardsById: cardsById, selectedId: $selectedId,
                                 deckFilter: deckFilter, crossCourseOnly: crossCourseOnly)
                    // A rebuilt map starts a fresh layout.
                    .id(map.builtAt)
                    .overlay(alignment: .bottomLeading) {
                        ConceptMapLegend()
                            .padding()
                    }
            }
        }
        .sheet(isPresented: sheetShown) {
            if let id = selectedId, let concept = map.nodes.first(where: { $0.id == id }) {
                ConceptDetailSheet(concept: concept, map: map, cardsById: cardsById,
                                   deckTitles: deckTitles) { selectedId = $0 }
                    .presentationDetents([.medium, .large])
                    // Keep the map usable behind the half-height sheet.
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
        }
    }

    /// Shown when decks or cards changed since the map was built. Never rebuilds on its own.
    private var staleBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundStyle(theme.decoration)
                .accessibilityHidden(true)
            Text("You've added new cards since this map was built.")
                .font(theme.text(.footnote))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Rebuild") { Task { await build() } }
                .font(theme.text(.footnote, weight: .bold))
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(theme.decoration.opacity(0.12))
    }

    /// The sheet is open while a concept is selected; closing it clears the selection.
    private var sheetShown: Binding<Bool> {
        Binding {
            selectedId != nil
        } set: { isShown in
            if !isShown { selectedId = nil }
        }
    }

    private var deckTitles: [String: String] {
        Dictionary(store.decks.compactMap { deck in deck.id.map { ($0, deck.title) } },
                   uniquingKeysWith: { first, _ in first })
    }

    /// The decks that appear in the map, in the order of the home screen.
    private func mapDecks(_ map: ConceptMap) -> [(id: String, title: String)] {
        let used = Set(map.nodes.flatMap(\.deckIds))
        return store.decks.compactMap { deck in
            guard let id = deck.id, used.contains(id) else { return nil }
            return (id, deck.title)
        }
    }

    private var cardsById: [String: Card] {
        Dictionary(store.cards.compactMap { card in card.id.map { ($0, card) } },
                   uniquingKeysWith: { first, _ in first })
    }

    private func load() async {
        do {
            if let saved = try await store.loadConceptMap() {
                map = saved
                phase = .ready
            } else {
                phase = .needsBuild
            }
        } catch {
            print("😡 ERROR: \(error.localizedDescription) loading the concept map")
            phase = .failed("Couldn't load your saved map. Check your connection and try again.")
        }
    }

    /// Builds a new map. On failure the previous map, if any, is kept.
    private func build() async {
        selectedId = nil
        phase = .building("Getting started…")
        do {
            let newMap = try await ConceptMapBuilder.build(decks: store.decks, cards: store.cards) { progress in
                switch progress {
                case .readingDecks(let count): phase = .building("Reading \(count) decks…")
                case .connecting: phase = .building("Connecting ideas…")
                }
            }
            map = newMap
            phase = .ready
            do {
                try await store.saveConceptMap(newMap)
            } catch {
                // The map still shows; it just won't be there next time.
                print("😡 ERROR: \(error.localizedDescription) saving the concept map")
            }
        } catch ConceptMapError.notEnoughMaterial {
            phase = .notEnoughMaterial
        } catch {
            print("😡 ERROR: \(error.localizedDescription) building the concept map")
            phase = .failed(error.localizedDescription)
        }
    }
}

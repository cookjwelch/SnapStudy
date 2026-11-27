import SwiftUI

/// The Concept Map screen (Labs). Loads the saved map, or builds one with AI,
/// and shows it as an interactive graph colored by mastery.
struct ConceptMapView: View {
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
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

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Concept Map")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                    if phase == .ready {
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
                    .font(.headline)
                Text("This can take up to a minute.")
                    .font(.footnote)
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
                ConceptMapCanvas(map: map, cardsById: cardsById, selectedId: $selectedId)
                    // A rebuilt map starts a fresh layout.
                    .id(map.builtAt)
            }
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

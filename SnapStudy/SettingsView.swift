import SwiftUI

/// App settings. For now it holds the Labs section with the experimental features.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false
    @AppStorage(LabsKey.coldCall) private var coldCallEnabled = false
    @AppStorage(LabsKey.coldCallNaturalVoice) private var naturalVoiceEnabled = false
    @AppStorage(LabsKey.siriAndWidgets) private var siriAndWidgetsEnabled = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $conceptMapEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Concept Map")
                            Text("See how ideas connect across your decks.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    #if DEBUG
                    // Developer check for the layout engine. Hidden in release builds and when the flag is off.
                    if conceptMapEnabled {
                        NavigationLink("Layout preview (debug)") {
                            ConceptMapDebugView()
                        }
                    }
                    #endif
                    Toggle(isOn: $coldCallEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cold Call")
                            Text("A professor quizzes you out loud and grades your answer.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if coldCallEnabled {
                        Toggle(isOn: $naturalVoiceEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Natural voice (experimental)")
                                Text("The professor speaks with a natural Gemini voice. Needs Wi-Fi, and falls back to the iPhone voice.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    #if DEBUG
                    if coldCallEnabled {
                        NavigationLink("Grading preview (debug)") {
                            ColdCallDebugView()
                        }
                        NavigationLink("Session (debug)") {
                            ColdCallDebugLauncher()
                        }
                    }
                    #endif
                    Toggle(isOn: $siriAndWidgetsEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Siri and Widgets")
                            Text("Start studying with Siri, Shortcuts and Spotlight, and answer cards from the home screen.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Labs")
                } footer: {
                    Text("Experimental features. When a feature is off, it is completely hidden.")
                }

                #if DEBUG
                DemoDataSection()
                #endif
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#if DEBUG
/// Debug builds only: load or remove the three demo decks and their study history.
/// Meant for a separate demo account.
struct DemoDataSection: View {
    @Environment(DeckStore.self) private var store
    @State private var confirmLoad = false
    @State private var isWorking = false
    @State private var status: String?

    private var demoLoaded: Bool {
        store.decks.contains { DemoData.deckTitles.contains($0.title) }
    }

    var body: some View {
        Section {
            Button("Load demo data") { confirmLoad = true }
                .disabled(isWorking || demoLoaded)
            Button("Remove demo data", role: .destructive) {
                Task { await remove() }
            }
            .disabled(isWorking || !demoLoaded)
            if isWorking {
                ProgressView()
            }
            if let status {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Developer")
        } footer: {
            Text("Adds Corporate Finance, Marketing Strategy and Operations Management decks with three weeks of study history to the signed-in account. Use a separate demo account.")
        }
        .confirmationDialog("Add the three demo decks and their study history to this account?",
                            isPresented: $confirmLoad, titleVisibility: .visible) {
            Button("Load demo data") { Task { await load() } }
        }
    }

    private func load() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let decks = DemoData.simulate()
            try await store.saveDemoData(decks)
            let reviews = decks.reduce(0) { $0 + $1.cards.reduce(0) { $0 + $1.reviews.count } }
            status = "Loaded 3 decks, \(decks.reduce(0) { $0 + $1.cards.count }) cards and \(reviews) past reviews."
        } catch {
            print("😡 ERROR: \(error.localizedDescription) loading demo data")
            status = "Couldn't load demo data: \(error.localizedDescription)"
        }
    }

    private func remove() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await store.removeDemoData(titles: DemoData.deckTitles)
            status = "Removed the demo decks, their cards and their study history."
        } catch {
            print("😡 ERROR: \(error.localizedDescription) removing demo data")
            status = "Couldn't remove demo data: \(error.localizedDescription)"
        }
    }
}
#endif

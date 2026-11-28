import SwiftUI

/// App settings. For now it holds the Labs section with the experimental features.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(AuthService.self) private var auth
    @State private var showCreateAccount = false
    @State private var showDeleteAccount = false
    @AppStorage(AnalyticsService.enabledKey) private var shareUsageData = true
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false
    @AppStorage(LabsKey.coldCall) private var coldCallEnabled = false
    @AppStorage(LabsKey.coldCallNaturalVoice) private var naturalVoiceEnabled = false
    @AppStorage(LabsKey.siriAndWidgets) private var siriAndWidgetsEnabled = false

    var body: some View {
        NavigationStack {
            Form {
                if auth.isAnonymous {
                    Section {
                        Button("Create account") { showCreateAccount = true }
                    } header: {
                        Text("Guest")
                    } footer: {
                        Text("You're using SnapStudy as a guest. Guest decks live only on this account and disappear if the app is deleted.")
                    }
                    .themedRow(.plain)
                }

                AppearanceSection()

                Section {
                    Toggle(isOn: $conceptMapEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Concept Map")
                            Text("See how ideas connect across your decks.")
                                .font(theme.text(.footnote))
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
                                .font(theme.text(.footnote))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if coldCallEnabled {
                        Toggle(isOn: $naturalVoiceEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Natural voice (experimental)")
                                Text("The professor speaks with a natural Gemini voice. Needs Wi-Fi, and falls back to the iPhone voice.")
                                    .font(theme.text(.footnote))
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
                                .font(theme.text(.footnote))
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Labs")
                } footer: {
                    Text("Experimental features. When a feature is off, it is completely hidden.")
                }
                .themedRow(.plain)

                Section {
                    Toggle("Share anonymous usage data", isOn: $shareUsageData)
                    if let url = BetaConfig.privacyPolicyURL {
                        Link("Privacy policy", destination: url)
                    }
                } footer: {
                    Text("Counts like decks made and reviews finished. Never your cards, deck names or email.")
                }
                .themedRow(.plain)

                #if DEBUG
                DemoDataSection()
                #endif

                // Apple requires in-app deletion for any app with accounts. Guests too.
                Section {
                    Button("Delete account", role: .destructive) { showDeleteAccount = true }
                }
                .themedRow(.plain)
            }
            .themedListBackground()
            .sheet(isPresented: $showCreateAccount) {
                CreateAccountView()
            }
            .sheet(isPresented: $showDeleteAccount) {
                DeleteAccountView()
            }
            .onChange(of: shareUsageData) {
                AnalyticsService.apply(enabled: shareUsageData)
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

/// Classic or Heights. The change applies to the whole app right away.
struct AppearanceSection: View {
    @AppStorage(ThemeChoice.storageKey) private var themeChoice = ThemeChoice.defaultChoice.rawValue
    @Environment(\.colorScheme) private var colorScheme

    /// The picker works with ThemeChoice; storage keeps the raw text.
    private var selection: Binding<ThemeChoice> {
        Binding {
            ThemeChoice(stored: themeChoice)
        } set: { choice in
            themeChoice = choice.rawValue
        }
    }

    var body: some View {
        Section {
            Picker("Appearance", selection: selection) {
                ForEach(ThemeChoice.allCases) { choice in
                    HStack(spacing: 12) {
                        ThemeSwatch(theme: Theme.resolve(choice, colorScheme: colorScheme))
                        Text(choice.title)
                    }
                    .tag(choice)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("Appearance")
        } footer: {
            Text("Heights follows dark mode unless you pick always light.")
        }
        .themedRow(.plain)
    }
}

/// A tiny preview of a theme: its background with a card, a gold bar and a main button.
struct ThemeSwatch: View {
    let theme: Theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(theme.background)
            VStack(spacing: 3) {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(theme.accent)
                        .frame(height: 2)
                    Rectangle()
                        .fill(theme.surface)
                }
                .clipShape(.rect(cornerRadius: 2))
                RoundedRectangle(cornerRadius: 2)
                    .fill(theme.primary)
                    .frame(height: 5)
            }
            .padding(4)
        }
        .frame(width: 34, height: 26)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary, lineWidth: 0.5))
        // The name next to it says which theme this is.
        .accessibilityHidden(true)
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

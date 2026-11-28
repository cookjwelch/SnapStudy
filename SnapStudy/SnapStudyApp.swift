import SwiftUI
import WidgetKit
import FirebaseCore
import FirebaseAppCheck

@main
struct SnapStudyApp: App {
    @State private var auth: AuthService
    @State private var store: DeckStore

    init() {
        // Firebase must be configured before any service touches Auth or Firestore,
        // so the services are created here instead of with default values.

        // App Check proves requests come from this app. The debug provider prints a
        // token in the console that gets registered in the Firebase console.
        // It has to be set before FirebaseApp.configure().
        AppCheckSetup.install()

        FirebaseApp.configure()
        AnalyticsService.configure()
        _auth = State(initialValue: AuthService())
        _store = State(initialValue: DeckStore())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(auth)
                .environment(store)
        }
    }
}

/// Shows the login screen or the app, and starts/stops the Firestore listeners
/// whenever the signed-in user changes.
struct RootView: View {
    @Environment(AuthService.self) private var auth
    @Environment(DeckStore.self) private var store
    @AppStorage(ReminderSettings.enabledKey) private var remindersOn = false
    @AppStorage(ReminderSettings.minutesKey) private var reminderMinutes = ReminderSettings.defaultMinutes
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter.shared
    /// Screens opened by Siri, Shortcuts or Spotlight.
    @State private var routedSession: ReviewSession?
    @State private var routedColdCall: ColdCallSession?
    @State private var showRoutedConceptMap = false
    @AppStorage(LabsKey.siriAndWidgets) private var siriAndWidgetsEnabled = false
    @AppStorage(LabsKey.coldCall) private var coldCallEnabled = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false
    @AppStorage(ThemeChoice.storageKey) private var themeChoice = ThemeChoice.defaultChoice.rawValue
    @Environment(\.colorScheme) private var colorScheme
    /// True after "I have an account" on the welcome screen.
    @State private var wantsLogin = false

    private var appearance: ThemeChoice { ThemeChoice(stored: themeChoice) }

    /// Everything the reminders depend on. When any of it changes, they get rescheduled.
    private struct ReminderInputs: Equatable {
        let isOn: Bool
        let minutes: Int
        let dueDates: [Date]
    }

    var body: some View {
        Group {
            switch GuestFlow.screen(isSignedIn: auth.uid != nil, guestModeEnabled: BetaConfig.guestModeEnabled,
                                    wantsLogin: wantsLogin) {
            case .home:
                DeckListView()
            case .welcome:
                WelcomeView(onHaveAccount: { wantsLogin = true })
            case .login:
                LoginView(onBack: BetaConfig.guestModeEnabled ? { wantsLogin = false } : nil)
            }
        }
        .onChange(of: auth.uid, initial: true) { _, uid in
            if let uid {
                store.start(uid: uid)
            } else {
                store.stop()
            }
        }
        // Runs once at launch and again whenever studying, saving a deck,
        // signing out, or the reminder settings change the inputs.
        .task(id: ReminderInputs(isOn: remindersOn, minutes: reminderMinutes, dueDates: store.cards.map(\.dueDate))) {
            await updateReminders()
        }
        // The widget and intents can't see these settings, so copy them to the
        // shared App Group storage at launch and whenever one changes.
        .onChange(of: [siriAndWidgetsEnabled, coldCallEnabled, conceptMapEnabled], initial: true) {
            SharedDefaults.mirrorLabsFlags()
            WidgetSync.updateSpotlight(decks: StudySnapshot.load(from: AppGroup.snapshotFile)?.decks ?? [])
        }
        // Ratings given on the widget are applied once the cards have loaded,
        // and again every time the app comes back to the foreground.
        .onChange(of: store.hasLoadedCards) {
            store.drainPendingRatings()
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                store.drainPendingRatings()
                AnalyticsService.logActiveDayIfNeeded()
            }
        }
        // Siri and Shortcuts set a route. It waits until the user is signed in
        // and the cards have loaded, then opens.
        .onChange(of: router.pending, initial: true) { openPendingRoute() }
        .onChange(of: store.hasLoadedCards) { openPendingRoute() }
        // .id gives each new session a fresh screen. Without it, starting a different
        // deck while a review is open kept the old deck's cards under the new title.
        .fullScreenCover(item: $routedSession) { session in
            ReviewView(session: session)
                .id(session.id)
        }
        .fullScreenCover(item: $routedColdCall) { session in
            ColdCallView(session: session)
                .id(session.id)
        }
        .fullScreenCover(isPresented: $showRoutedConceptMap) {
            ConceptMapView()
        }
        // The Appearance choice. Set last so every screen, sheet and cover gets it.
        // "Heights: always light" also keeps the system parts (lists, sheets) light.
        .environment(\.theme, Theme.resolve(appearance, colorScheme: colorScheme))
        // Atkinson Hyperlegible for everything that doesn't pick its own font, in the
        // default (Classic) look only. Heights keeps its own fonts.
        .font(appearance == .classic ? Font.app(.body) : nil)
        // Heights tints links, toggles and icons maroon (gold at night). Classic keeps the accent color.
        .tint(appearance == .classic ? nil : Theme.resolve(appearance, colorScheme: colorScheme).textAccent)
        .preferredColorScheme(appearance == .heightsAlwaysLight ? .light : nil)
        .onChange(of: themeChoice, initial: true) {
            SharedDefaults.mirrorTheme()
            // The widget reads the choice from the App Group, so redraw it now.
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Opens the screen an App Intent asked for. A review with nothing due
    /// becomes a practice round, so Siri never opens an empty screen.
    private func openPendingRoute() {
        guard let route = router.pending, auth.uid != nil, store.hasLoadedCards else { return }
        router.pending = nil
        // Only one screen opened by Siri at a time.
        routedSession = nil
        routedColdCall?.end()
        routedColdCall = nil
        showRoutedConceptMap = false
        switch route {
        case .review(let deckId):
            let deck = store.decks.first { $0.id == deckId }
            let title = deck?.title ?? "All Decks"
            let due = store.dueCards(in: deck)
            if !due.isEmpty {
                routedSession = ReviewSession(title: title, cards: due, source: .siri)
            } else {
                let all = deck.map { store.cards(in: $0) } ?? store.cards
                guard !all.isEmpty else { return }
                routedSession = ReviewSession(title: "Practice: \(title)", cards: all.shuffled(), isPractice: true)
            }
        case .coldCall(let deckId):
            guard ColdCallAccess.isAvailable(labsFlag: coldCallEnabled, voiceOverOn: voiceOverOn) else { return }
            let deck = store.decks.first { $0.id == deckId }
            let cards = deck.map { store.cards(in: $0) } ?? store.cards
            guard !cards.isEmpty else { return }
            routedColdCall = ColdCallSession.withSavedSettings(title: deck?.title ?? "All Decks", cards: cards, store: store)
        case .conceptMap:
            guard conceptMapEnabled else { return }
            showRoutedConceptMap = true
        }
    }

    private func updateReminders() async {
        // Signed out or reminders off: no notifications.
        guard remindersOn, auth.uid != nil else {
            ReminderService.clearAll()
            return
        }
        guard await ReminderService.isAllowed() else { return }
        let plan = ReminderPlanner.plan(
            dueDates: store.cards.map(\.dueDate),
            minutesAfterMidnight: reminderMinutes
        )
        await ReminderService.schedule(plan)
    }
}

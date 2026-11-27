import SwiftUI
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
        let providerFactory = AppCheckDebugProviderFactory()
        AppCheck.setAppCheckProviderFactory(providerFactory)

        FirebaseApp.configure()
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
    @AppStorage(LabsKey.siriAndWidgets) private var siriAndWidgetsEnabled = false
    @AppStorage(LabsKey.coldCall) private var coldCallEnabled = false
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false

    /// Everything the reminders depend on. When any of it changes, they get rescheduled.
    private struct ReminderInputs: Equatable {
        let isOn: Bool
        let minutes: Int
        let dueDates: [Date]
    }

    var body: some View {
        Group {
            if auth.uid != nil {
                DeckListView()
            } else {
                LoginView()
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
        }
        // Ratings given on the widget are applied once the cards have loaded,
        // and again every time the app comes back to the foreground.
        .onChange(of: store.hasLoadedCards) {
            store.drainPendingRatings()
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { store.drainPendingRatings() }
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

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
    }
}

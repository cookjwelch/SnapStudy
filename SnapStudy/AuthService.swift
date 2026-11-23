import Foundation
import FirebaseAuth
import Observation

@MainActor
@Observable
final class AuthService {
    private(set) var uid: String?
    var errorMessage: String?

    @ObservationIgnored private var handle: AuthStateDidChangeListenerHandle?

    init() {
        uid = Auth.auth().currentUser?.uid
        handle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let newUID = user?.uid
            Task { @MainActor in self?.uid = newUID }
        }
    }

    func signIn(email: String, password: String) async {
        errorMessage = nil
        do {
            try await Auth.auth().signIn(withEmail: email, password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signUp(email: String, password: String) async {
        errorMessage = nil
        do {
            try await Auth.auth().createUser(withEmail: email, password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        try? Auth.auth().signOut()
    }
}

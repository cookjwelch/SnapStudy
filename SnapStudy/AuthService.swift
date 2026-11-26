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
            print("😡 ERROR: \(error.localizedDescription) signing in \(email)")
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    func signUp(email: String, password: String) async {
        errorMessage = nil
        do {
            try await Auth.auth().createUser(withEmail: email, password: password)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) creating account for \(email)")
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    /// Turns Firebase's technical sign-in errors into plain English.
    private static func friendlyMessage(for error: Error) -> String {
        switch AuthErrorCode(rawValue: (error as NSError).code) {
        case .wrongPassword, .invalidCredential, .userNotFound:
            "Wrong email or password."
        case .emailAlreadyInUse:
            "An account with this email already exists. Try Sign In instead."
        case .invalidEmail:
            "That doesn't look like a valid email address."
        case .weakPassword:
            "Please choose a stronger password (at least 6 characters)."
        case .networkError:
            "No internet connection. Check your connection and try again."
        case .tooManyRequests:
            "Too many attempts. Please wait a minute and try again."
        default:
            error.localizedDescription
        }
    }

    func signOut() {
        try? Auth.auth().signOut()
    }
}

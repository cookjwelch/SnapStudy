import Foundation
import FirebaseAuth
import Observation

@MainActor
@Observable
final class AuthService {
    private(set) var uid: String?
    /// True for someone using the app as a guest (anonymous sign-in).
    private(set) var isAnonymous = false
    var errorMessage: String?

    /// What happened when a guest tried to create an account.
    enum UpgradeResult: Equatable {
        case upgraded
        /// The email already has an account, so the guest can sign in to it instead.
        case accountExists
        case failed
    }

    @ObservationIgnored private var handle: AuthStateDidChangeListenerHandle?

    init() {
        uid = Auth.auth().currentUser?.uid
        isAnonymous = Auth.auth().currentUser?.isAnonymous ?? false
        handle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let newUID = user?.uid
            let anonymous = user?.isAnonymous ?? false
            Task { @MainActor in
                self?.uid = newUID
                self?.isAnonymous = anonymous
            }
        }
    }

    func signIn(email: String, password: String) async {
        errorMessage = nil
        do {
            try await Auth.auth().signIn(withEmail: email, password: password)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) signing in with email")
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    func signUp(email: String, password: String) async {
        errorMessage = nil
        do {
            try await Auth.auth().createUser(withEmail: email, password: password)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) creating an account")
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    /// "Try it now": a real account with no email, so scanning and studying work right away.
    func signInAsGuest() async {
        errorMessage = nil
        do {
            try await Auth.auth().signInAnonymously()
        } catch {
            print("😡 ERROR: \(error.localizedDescription) signing in as a guest")
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    /// Turns the guest into an email account. Linking keeps the same uid, so every deck
    /// and card stays where it is and nothing has to be copied.
    func upgrade(email: String, password: String) async -> UpgradeResult {
        errorMessage = nil
        guard let user = Auth.auth().currentUser, user.isAnonymous else { return .failed }
        do {
            try await user.link(with: EmailAuthProvider.credential(withEmail: email, password: password))
            isAnonymous = Auth.auth().currentUser?.isAnonymous ?? false
            return .upgraded
        } catch {
            print("😡 ERROR: \(error.localizedDescription) linking a guest to an email account")
            switch AuthErrorCode(rawValue: (error as NSError).code) {
            case .emailAlreadyInUse, .credentialAlreadyInUse:
                return .accountExists
            default:
                errorMessage = Self.friendlyMessage(for: error)
                return .failed
            }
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
        do {
            try Auth.auth().signOut()
        } catch {
            print("😡 ERROR: \(error.localizedDescription) signing out")
            errorMessage = error.localizedDescription
        }
    }
}

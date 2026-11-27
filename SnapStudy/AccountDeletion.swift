import Foundation
import FirebaseAuth
import FirebaseFirestore

/// The plain facts about deleting an account. No Firebase, so it is unit tested.
nonisolated enum DeletionPlan {
    /// Everything the app writes under users/{uid}, one collection at a time.
    /// `usage` and `cardFeedback` style data from later milestones is listed here too.
    static let collections = ["decks", "cards", "reviews", "conceptMaps", "usage"]

    /// Firestore allows at most 500 writes in one batch.
    static let batchLimit = 500

    /// The person must type DELETE exactly before the final button turns on.
    static let confirmationWord = "DELETE"

    static func canConfirm(typed: String) -> Bool {
        typed.trimmingCharacters(in: .whitespaces) == confirmationWord
    }
}

/// Deletes everything a person has stored. Order matters: the Firestore data goes
/// first, because once the sign-in is gone the security rules would block it.
@MainActor
final class AccountDeletionService {
    enum DeletionError: Error, Equatable {
        /// Firebase wants a fresh sign-in before it deletes the account.
        case requiresRecentLogin
        case failed(String)
    }

    private let db = Firestore.firestore()

    /// True when the person signed in with an email and password (guests never are).
    static var usesPassword: Bool {
        Auth.auth().currentUser?.providerData.contains { $0.providerID == "password" } ?? false
    }

    /// Step 1: every deck, card, review, concept map and usage document, then the user document.
    func deleteData(uid: String) async throws {
        let user = db.collection("users").document(uid)
        do {
            for name in DeletionPlan.collections {
                try await deleteCollection(user.collection(name))
            }
            try await user.delete()
        } catch {
            print("😡 ERROR: \(error.localizedDescription) deleting the data for an account")
            throw DeletionError.failed(error.localizedDescription)
        }
    }

    /// Firestore doesn't delete subcollections by itself. This reads up to 500
    /// documents, deletes them in one batch, and repeats until the collection is empty.
    private func deleteCollection(_ collection: CollectionReference) async throws {
        while true {
            let snapshot = try await collection.limit(to: DeletionPlan.batchLimit).getDocuments()
            if snapshot.documents.isEmpty { return }
            let batch = db.batch()
            for document in snapshot.documents {
                batch.deleteDocument(document.reference)
            }
            try await batch.commit()
        }
    }

    /// Step 2: the sign-in itself.
    func deleteSignIn() async throws {
        guard let user = Auth.auth().currentUser else { return }
        do {
            try await user.delete()
        } catch {
            if AuthErrorCode(rawValue: (error as NSError).code) == .requiresRecentLogin {
                throw DeletionError.requiresRecentLogin
            }
            print("😡 ERROR: \(error.localizedDescription) deleting the sign-in")
            throw DeletionError.failed(error.localizedDescription)
        }
    }

    /// Asks for the password again, so Firebase will allow the delete.
    func reauthenticate(password: String) async throws {
        guard let user = Auth.auth().currentUser, let email = user.email else { return }
        do {
            try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
        } catch {
            print("😡 ERROR: \(error.localizedDescription) re-checking the password")
            throw DeletionError.failed("That password didn't work. Try again.")
        }
    }

    /// Step 3: nothing of the account is left on the phone.
    func clearLocalData() {
        StudySnapshot.clear(file: AppGroup.snapshotFile)
        PendingRatingQueue(file: AppGroup.queueFile).clear()
        WidgetSync.clear()
        WidgetSync.updateSpotlight(decks: [])
        UserDefaults.standard.removeObject(forKey: GuestFlow.dismissalsKey)
        UserDefaults.standard.removeObject(forKey: GuestFlow.sessionsKey)
    }
}

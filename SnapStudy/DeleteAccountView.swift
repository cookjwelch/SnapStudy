import SwiftUI

/// The confirmation screen for deleting an account. Type DELETE, then confirm.
struct DeleteAccountView: View {
    @Environment(DeckStore.self) private var store
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    @State private var typed = ""
    @State private var password = ""
    @State private var isWorking = false
    @State private var needsPassword = false
    @State private var dataDeleted = false
    @State private var errorMessage: String?

    private let service = AccountDeletionService()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("This permanently deletes every deck, card, review and concept map in this account. It can't be undone and can't be recovered.")
                        .foregroundStyle(theme.textPrimary)
                    if auth.isAnonymous {
                        Text("This is a guest account, so your guest decks will be gone for good.")
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                .themedRow(.plain)

                Section {
                    TextField("Type DELETE", text: $typed)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .disabled(isWorking)
                } header: {
                    Text("To confirm")
                }
                .themedRow(.plain)

                if needsPassword {
                    Section {
                        SecureField("Password", text: $password)
                            .textContentType(.password)
                    } header: {
                        Text("Enter your password again")
                    } footer: {
                        Text("For your safety, Firebase asks you to sign in again before deleting an account.")
                    }
                    .themedRow(.plain)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(theme.error)
                    }
                    .themedRow(.plain)
                }

                Section {
                    Button(role: .destructive) {
                        Task { await delete() }
                    } label: {
                        HStack {
                            Text(needsPassword ? "Confirm and delete" : "Delete my account")
                            if isWorking { ProgressView() }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(!DeletionPlan.canConfirm(typed: typed) || isWorking
                              || (needsPassword && password.isEmpty))
                }
                .themedRow(.plain)
            }
            .themedListBackground()
            .navigationTitle("Delete Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isWorking)
                }
            }
            .interactiveDismissDisabled(isWorking)
        }
    }

    /// Data first, then the sign-in. If Firebase wants the password again, the data
    /// is already gone, so the retry only repeats the last step.
    private func delete() async {
        guard let uid = auth.uid else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            if !dataDeleted {
                try await service.deleteData(uid: uid)
                dataDeleted = true
                // Stop the live listeners before the sign-in disappears, so they don't report errors.
                store.stop()
            }
            if needsPassword {
                try await service.reauthenticate(password: password)
            }
            try await service.deleteSignIn()
            service.clearLocalData()
            // The sign-in is gone, so the app returns to the welcome screen by itself.
        } catch AccountDeletionService.DeletionError.requiresRecentLogin {
            needsPassword = AccountDeletionService.usesPassword
            errorMessage = needsPassword ? "Enter your password to finish deleting." : "Sign out, sign in again, then try deleting once more."
        } catch AccountDeletionService.DeletionError.failed(let message) {
            errorMessage = message
        } catch {
            print("😡 ERROR: \(error.localizedDescription) deleting the account")
            errorMessage = error.localizedDescription
        }
    }
}

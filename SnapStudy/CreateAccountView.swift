import SwiftUI

/// Turns a guest into a full account. The decks stay, because the account is the same one.
struct CreateAccountView: View {
    @Environment(AuthService.self) private var auth
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var email = ""
    @State private var password = ""
    @State private var isWorking = false
    @State private var showExistsDialog = false

    private var canSubmit: Bool {
        email.contains("@") && password.count >= 6 && !isWorking
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Create a free account so you don't lose your decks. Everything you made as a guest stays.")
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .themedField()
                SecureField("Password (6+ characters)", text: $password)
                    .textContentType(.newPassword)
                    .themedField()

                if let message = auth.errorMessage {
                    Text(message)
                        .font(theme.text(.footnote))
                        .foregroundStyle(theme.error)
                        .multilineTextAlignment(.center)
                }

                Button {
                    Task { await create() }
                } label: {
                    Text("Create Account").frame(maxWidth: .infinity)
                }
                .themedPrimaryButton()
                .controlSize(.large)
                .disabled(!canSubmit)

                if isWorking {
                    ProgressView("Please wait…")
                }
                Spacer()
            }
            .padding(24)
            .themedPage()
            .navigationTitle("Create Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            // The email already has an account. Signing in to it leaves guest decks behind.
            .confirmationDialog("That email already has an account.", isPresented: $showExistsDialog,
                                titleVisibility: .visible) {
                Button("Sign in anyway", role: .destructive) {
                    Task { await signInAnyway() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Signing in to it will leave your guest decks behind.")
            }
        }
    }

    private func create() async {
        isWorking = true
        defer { isWorking = false }
        switch await auth.upgrade(email: email, password: password) {
        case .upgraded:
            AnalyticsService.accountUpgraded(decksAtUpgrade: store.decks.count)
            dismiss()
        case .accountExists:
            showExistsDialog = true
        case .failed:
            break
        }
    }

    private func signInAnyway() async {
        isWorking = true
        defer { isWorking = false }
        await auth.signIn(email: email, password: password)
        if auth.errorMessage == nil { dismiss() }
    }
}

/// The dismissible nudge on the home screen for guests.
struct GuestBanner: View {
    let onCreate: () -> Void
    let onDismiss: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Save your decks. Create a free account so you don't lose them.")
                    .font(theme.text(.subheadline))
                    .foregroundStyle(theme.textPrimary)
                Button("Create account", action: onCreate)
                    .font(theme.text(.subheadline, weight: .bold))
                    .buttonStyle(.borderless)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(theme.text(.footnote, weight: .bold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
    }
}

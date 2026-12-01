import SwiftUI

struct LoginView: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.theme) private var theme
    /// Set when the welcome screen opened this one, so there is a way back.
    var onBack: (() -> Void)?
    @State private var email = ""
    @State private var password = ""
    @State private var isWorking = false

    private var canSubmit: Bool {
        email.contains("@") && password.count >= 6 && !isWorking
    }

    /// Why the buttons are still off, once something has been typed.
    private var hint: String? {
        if !email.isEmpty && !email.contains("@") { return "Enter a full email address." }
        if !password.isEmpty && password.count < 6 { return "Passwords need at least 6 characters." }
        return nil
    }

    var body: some View {
        CenteredScroll {
            content
        }
        // Back sits in its own bar at the top, so the keyboard can't push it out of reach.
        .safeAreaInset(edge: .top, spacing: 0) {
            if let onBack {
                HStack {
                    Button("Back", systemImage: "chevron.left") {
                        // Clearing the fields first stops iOS offering to save a half-typed password.
                        email = ""
                        password = ""
                        onBack()
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                // A solid bar, so scrolled content passes under it instead of through it.
                .background(theme.isClassic ? Color(.systemBackground) : theme.background)
            }
        }
        .themedPage()
    }

    private var content: some View {
        VStack(spacing: 24) {
            BrandHeader()

            VStack(spacing: 12) {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .themedField()
                SecureField("Password (6+ characters)", text: $password)
                    .textContentType(.password)
                    .themedField()
                if let hint {
                    Text(hint)
                        .font(theme.text(.footnote))
                        .foregroundStyle(theme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if let message = auth.errorMessage {
                Text(message)
                    .font(theme.text(.footnote))
                    .foregroundStyle(theme.error)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 12) {
                Button {
                    submit { await auth.signIn(email: email, password: password) }
                } label: {
                    Text("Sign In").frame(maxWidth: .infinity)
                }
                .themedPrimaryButton()

                Button {
                    submit { await auth.signUp(email: email, password: password) }
                } label: {
                    Text("Create Account").frame(maxWidth: .infinity)
                }
                .themedSecondaryButton()
            }
            .controlSize(.large)
            .disabled(!canSubmit)

            if isWorking {
                ProgressView("Please wait…")
            }
        }
    }

    private func submit(_ action: @escaping () async -> Void) {
        isWorking = true
        Task {
            await action()
            isWorking = false
        }
    }
}

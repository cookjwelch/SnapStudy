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

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 8) {
                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("SnapStudy")
                    .font(theme.display(40, relativeTo: .largeTitle, weight: .bold, classic: .app(.largeTitle, weight: .bold)))
                    .foregroundStyle(theme.textPrimary)
                Text("Scan your notes. Study what matters.")
                    .foregroundStyle(theme.textSecondary)
            }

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

            Spacer()
        }
        .padding(24)
        .overlay(alignment: .topLeading) {
            if let onBack {
                Button("Back", systemImage: "chevron.left", action: onBack)
                    .padding(.leading, 12)
                    .padding(.top, 8)
            }
        }
        .themedPage()
    }

    private func submit(_ action: @escaping () async -> Void) {
        isWorking = true
        Task {
            await action()
            isWorking = false
        }
    }
}

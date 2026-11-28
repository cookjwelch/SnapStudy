import SwiftUI

/// The first screen a new person sees: try the app as a guest, or sign in.
struct WelcomeView: View {
    let onHaveAccount: () -> Void
    @Environment(AuthService.self) private var auth
    @Environment(\.theme) private var theme
    @State private var isWorking = false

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
                    .multilineTextAlignment(.center)
            }

            if let message = auth.errorMessage {
                Text(message)
                    .font(theme.text(.footnote))
                    .foregroundStyle(theme.error)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 12) {
                Button {
                    isWorking = true
                    Task {
                        await auth.signInAsGuest()
                        isWorking = false
                    }
                } label: {
                    Text("Try it now").frame(maxWidth: .infinity)
                }
                .themedPrimaryButton()
                .disabled(isWorking)

                Button(action: onHaveAccount) {
                    Text("I have an account").frame(maxWidth: .infinity)
                }
                .themedSecondaryButton()
            }
            .controlSize(.large)

            if isWorking {
                ProgressView("Setting things up…")
            }

            Text("No sign-up needed. You can create an account later and keep everything.")
                .font(theme.text(.footnote))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)

            if let url = BetaConfig.privacyPolicyURL {
                Link("Privacy policy", destination: url)
                    .font(theme.text(.footnote))
            }

            Spacer()
        }
        .padding(24)
        .themedPage()
    }
}

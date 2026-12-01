import SwiftUI

/// The first screen a new person sees: try the app as a guest, or sign in.
struct WelcomeView: View {
    let onHaveAccount: () -> Void
    @Environment(AuthService.self) private var auth
    @Environment(\.theme) private var theme
    @State private var isWorking = false

    var body: some View {
        CenteredScroll {
            content
        }
        .themedPage()
    }

    private var content: some View {
        VStack(spacing: 24) {
            BrandHeader()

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
        }
    }
}

/// The app's logo, name and tagline, shared by the welcome and sign-in screens.
/// Index Card shows the speech-bubble card from the icon and launch screen.
struct BrandHeader: View {
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .largeTitle) private var logoSize: CGFloat = 88

    var body: some View {
        VStack(spacing: 8) {
            if theme.isIndexCard {
                Image("LaunchLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: min(logoSize, 140), height: min(logoSize, 140))
                    .clipShape(.rect(cornerRadius: min(logoSize, 140) * 0.22))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            Text("SnapStudy")
                .font(theme.display(40, relativeTo: .largeTitle, weight: .bold, classic: .app(.largeTitle, weight: .bold)))
                .foregroundStyle(theme.textPrimary)
                // One word, so it shrinks a little at huge text sizes instead of breaking mid-word.
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            Text("Scan your notes. Study what matters.")
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
        }
    }
}

/// Centers short content on the screen, and scrolls when it doesn't fit (large text
/// sizes, or the keyboard). Any drag on the content puts the keyboard away.
struct CenteredScroll<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content()
                    .padding(24)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollDismissesKeyboard(.immediately)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

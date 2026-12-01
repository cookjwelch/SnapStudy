import SwiftUI

/// A row of bars that grows with the microphone level, so the audience can see the app hearing you.
struct LevelMeter: View {
    let level: Double
    @Environment(\.theme) private var theme
    private let barCount = 12

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { index in
                let lit = Double(index) / Double(barCount) < level
                Capsule()
                    .fill(lit ? theme.accent : Color.secondary.opacity(0.25))
                    .frame(width: 6, height: 8 + CGFloat(index) * 2)
            }
        }
        .frame(height: 32, alignment: .bottom)
        .animation(.easeOut(duration: 0.1), value: level)
        .accessibilityHidden(true)
    }
}

/// The answer button. In tap mode it starts listening and then becomes "I'm done".
/// In Hold to talk mode the app only listens while the button is held down.
struct ListenButton: View {
    let holdToTalk: Bool
    let isListening: Bool
    let start: () -> Void
    let finish: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        if holdToTalk {
            Label(isListening ? "Listening... let go when done" : "Hold to talk", systemImage: "mic.fill")
                .font(theme.text(.headline))
                .foregroundStyle(theme.isIndexCard && !isListening ? theme.textOnHeader : .white)
                .frame(maxWidth: .infinity)
                .padding()
                .background(isListening ? theme.again.background : theme.primary, in: .capsule)
                .onLongPressGesture(minimumDuration: 0, maximumDistance: 200) {
                } onPressingChanged: { pressing in
                    pressing ? start() : finish()
                }
                // VoiceOver users can't hold, so a double tap toggles listening instead.
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(isListening ? "I'm done" : "Answer out loud")
                .accessibilityAction { isListening ? finish() : start() }
        } else {
            if theme.isClassic {
                Button {
                    isListening ? finish() : start()
                } label: {
                    micLabel
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(isListening ? .red : .accentColor)
            } else {
                Button {
                    isListening ? finish() : start()
                } label: {
                    micLabel
                        .padding(.vertical, 14)
                        .foregroundStyle(theme.isIndexCard ? theme.textOnHeader : .white)
                        // Index Card: a big white "I'm done" pill with blue text on the blue screen.
                        .background(theme.isIndexCard ? theme.primary : (isListening ? theme.again.background : theme.primary),
                                    in: .rect(cornerRadius: theme.isIndexCard ? 100 : theme.buttonRadius))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var micLabel: some View {
        Label(isListening ? "I'm done" : "Answer out loud",
              systemImage: isListening ? "checkmark" : "mic.fill")
            .font(theme.text(.headline))
            .frame(maxWidth: .infinity)
    }
}

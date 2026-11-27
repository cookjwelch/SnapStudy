import SwiftUI

/// A row of bars that grows with the microphone level, so the audience can see the app hearing you.
struct LevelMeter: View {
    let level: Double
    private let barCount = 12

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { index in
                let lit = Double(index) / Double(barCount) < level
                Capsule()
                    .fill(lit ? Color.accentColor : Color.secondary.opacity(0.25))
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

    var body: some View {
        if holdToTalk {
            Label(isListening ? "Listening... let go when done" : "Hold to talk", systemImage: "mic.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding()
                .background(isListening ? Color.red : Color.accentColor, in: .capsule)
                .onLongPressGesture(minimumDuration: 0, maximumDistance: 200) {
                } onPressingChanged: { pressing in
                    pressing ? start() : finish()
                }
                // VoiceOver users can't hold, so a double tap toggles listening instead.
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(isListening ? "I'm done" : "Answer out loud")
                .accessibilityAction { isListening ? finish() : start() }
        } else {
            Button {
                isListening ? finish() : start()
            } label: {
                Label(isListening ? "I'm done" : "Answer out loud",
                      systemImage: isListening ? "checkmark" : "mic.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isListening ? .red : .accentColor)
        }
    }
}

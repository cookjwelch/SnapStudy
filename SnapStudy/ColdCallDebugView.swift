#if DEBUG
import SwiftUI

/// Debug builds only: grade a typed answer to check the AI grader and the
/// follow-up rules before any voice is involved. Nothing here changes a schedule.
struct ColdCallDebugView: View {
    @Environment(DeckStore.self) private var store
    @State private var cardID: String?
    @State private var tone: ColdCallTone = .supportive
    @State private var answer = ""
    @State private var firstAnswer = ""
    @State private var pendingFollowUp: String?
    @State private var grade: ColdCallGrade?
    @State private var isGrading = false
    @State private var errorMessage: String?

    private var card: Card? {
        store.cards.first { $0.id == cardID }
    }

    var body: some View {
        Form {
            Section("Card") {
                Picker("Card", selection: $cardID) {
                    Text("Choose a card").tag(String?.none)
                    ForEach(store.cards) { card in
                        Text(card.front).lineLimit(1).tag(card.id)
                    }
                }
                if let card {
                    Text(card.back)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Picker("Tone", selection: $tone) {
                    ForEach(ColdCallTone.allCases) { Text($0.rawValue).tag($0) }
                }
            }

            Section(pendingFollowUp.map { "Follow-up: \($0)" } ?? "Your answer") {
                TextField("Type what you would say", text: $answer, axis: .vertical)
                Button("Grade") { Task { await gradeAnswer() } }
                    .disabled(card == nil || isGrading)
                if isGrading { ProgressView() }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            if let grade {
                Section("Result") {
                    LabeledContent("Verdict", value: grade.verdict.rawValue.capitalized)
                    LabeledContent("Rating", value: grade.rating.label)
                    Text(grade.feedback)
                    if !grade.followUp.isEmpty {
                        Text("Follow-up: \(grade.followUp)").italic()
                    }
                }
            }
        }
        .navigationTitle("Grading preview")
        .onChange(of: cardID) { reset() }
    }

    private func reset() {
        answer = ""
        firstAnswer = ""
        pendingFollowUp = nil
        grade = nil
        errorMessage = nil
    }

    /// Mirrors what a cold call session will do: give-ups skip the AI, the policy
    /// decides the final rating, and at most one follow-up is asked per card.
    private func gradeAnswer() async {
        guard let card else { return }
        let followUpAsked = pendingFollowUp != nil
        errorMessage = nil
        isGrading = true
        defer { isGrading = false }

        let raw: ColdCallGrade
        if ColdCallPolicy.isGiveUp(answer) {
            raw = ColdCallPolicy.giveUpGrade(referenceAnswer: card.back)
        } else {
            do {
                raw = try await ColdCallGrader.grade(
                    question: card.front,
                    referenceAnswer: card.back,
                    transcript: answer,
                    tone: tone,
                    followUp: pendingFollowUp.map { .init(followUpQuestion: $0, firstAnswer: firstAnswer) }
                )
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }

        let final = ColdCallPolicy.finalize(raw, followUpAlreadyAsked: followUpAsked)
        grade = final
        if ColdCallPolicy.shouldAskFollowUp(final, followUpAlreadyAsked: followUpAsked) {
            firstAnswer = answer
            pendingFollowUp = final.followUp
        } else {
            pendingFollowUp = nil
        }
        answer = ""
    }
}
#endif

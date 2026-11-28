import SwiftUI

/// Slides up when a concept is tapped: what it is, how well it is known,
/// what it connects to, its cards, and buttons to study it.
struct ConceptDetailSheet: View {
    @Environment(\.theme) private var theme
    let concept: ConceptNode
    let map: ConceptMap
    let cardsById: [String: Card]
    let deckTitles: [String: String]
    /// Tapping a connected concept jumps to it.
    let onSelect: (String) -> Void

    @State private var session: ReviewSession?
    @State private var showColdCall = false
    @AppStorage(LabsKey.coldCall) private var coldCallEnabled = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var mastery: Double? { ConceptMastery.mastery(of: concept.cardIds, in: cardsById) }
    private var cards: [Card] { concept.cardIds.compactMap { cardsById[$0] } }
    private var nodesById: [String: ConceptNode] { Dictionary(uniqueKeysWithValues: map.nodes.map { ($0.id, $0) }) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header
                    studyButtons
                }
                .themedRow(.plain)

                let neighbors = ConceptMapQueries.neighbors(of: concept.id, in: map)
                if !neighbors.isEmpty {
                    Section("Connected concepts") {
                        ForEach(neighbors, id: \.id) { neighbor in
                            connectionRow(neighbor)
                        }
                    }
                }

                Section(cards.count == 1 ? "1 card" : "\(cards.count) cards") {
                    ForEach(cards) { card in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.front)
                            Text(card.isDue ? "Due now" : "Due \(card.dueDate.formatted(.relative(presentation: .named)))")
                                .font(theme.text(.caption))
                                .foregroundStyle(card.isDue ? theme.dueText : theme.textMuted)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .themedRow(.plain)
            }
            .listSectionSpacing(.compact)
            .contentMargins(.top, 4, for: .scrollContent)
            .themedListBackground()
            .navigationTitle(concept.name)
            .navigationBarTitleDisplayMode(.inline)
        }
        .fullScreenCover(item: $session) { session in
            ReviewView(session: session)
        }
        .sheet(isPresented: $showColdCall) {
            ColdCallSetupView(
                title: concept.name,
                cards: cards,
                extraCards: ConceptMapQueries.clusterCardIds(of: concept.id, in: map).compactMap { cardsById[$0] },
                concept: concept.name)
        }
    }

    // MARK: - Pieces

    private var header: some View {
        // The ring sits beside the summary normally, above it at the largest text sizes.
        (dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))) {
            MasteryRing(mastery: mastery)
            VStack(alignment: .leading, spacing: 6) {
                Text(concept.summary)
                Text(concept.deckIds.compactMap { deckTitles[$0] }.joined(separator: ", "))
                    .font(theme.text(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var studyButtons: some View {
        let own = ConceptMapQueries.studyPlan(cardIds: concept.cardIds, cardsById: cardsById)
        let cluster = ConceptMapQueries.studyPlan(
            cardIds: ConceptMapQueries.clusterCardIds(of: concept.id, in: map), cardsById: cardsById)
        return VStack(spacing: 8) {
            Button {
                start(own, title: concept.name)
            } label: {
                Text(own.isPractice ? "Practice these \(own.cards.count) cards" : "Study these \(own.cards.count) cards")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(own.cards.isEmpty)

            Button {
                start(cluster, title: "\(concept.name) and neighbors")
            } label: {
                Text(cluster.isPractice ? "Practice this cluster (\(cluster.cards.count))" : "Study this cluster (\(cluster.cards.count))")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(cluster.cards.isEmpty)

            // Labs: questions on this concept first, then on its neighbors.
            if ColdCallAccess.isAvailable(labsFlag: coldCallEnabled, voiceOverOn: voiceOverOn) {
                Button {
                    showColdCall = true
                } label: {
                    Label("Cold call me on this", systemImage: "mic.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(cards.isEmpty)
            }

            if own.isPractice {
                Text("Nothing here is due yet, so this is practice: your schedule won't change.")
                    .font(theme.text(.footnote))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .controlSize(.large)
    }

    private func connectionRow(_ neighbor: ConceptMapQueries.Neighbor) -> some View {
        let other = nodesById[neighbor.id]
        let name = other?.name ?? "Unknown concept"
        let crossCourse = other.map { Set($0.deckIds).isDisjoint(with: concept.deckIds) } ?? false
        let level = ConceptMastery.level(for: other.flatMap { ConceptMastery.mastery(of: $0.cardIds, in: cardsById) })
        return Button {
            onSelect(neighbor.id)
        } label: {
            (dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 10))) {
                Circle()
                    .fill(level.color(theme))
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .foregroundStyle(.primary)
                    // The arrow shows the link's direction: "→ drives" means this concept drives it.
                    Text(neighbor.outgoing ? "→ \(neighbor.label)" : "← \(neighbor.label)")
                        .font(theme.text(.caption))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if crossCourse {
                    Text("Other course")
                        .font(theme.text(.caption2, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        // VoiceOver reads the full relationship, e.g. "Net Present Value drives Customer Lifetime Value".
        .accessibilityLabel(neighbor.outgoing
            ? "\(concept.name) \(neighbor.label) \(name)\(crossCourse ? ", other course" : "")"
            : "\(name) \(neighbor.label) \(concept.name)\(crossCourse ? ", other course" : "")")
        .accessibilityHint("Shows this concept.")
    }

    private func start(_ plan: (cards: [Card], isPractice: Bool), title: String) {
        guard !plan.cards.isEmpty else { return }
        session = ReviewSession(
            title: plan.isPractice ? "Practice: \(title)" : title,
            cards: plan.isPractice ? plan.cards.shuffled() : plan.cards,
            isPractice: plan.isPractice)
    }
}

/// A ring that fills with the concept's mastery and uses its map color.
struct MasteryRing: View {
    @Environment(\.theme) private var theme
    let mastery: Double?
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 56

    var body: some View {
        let level = ConceptMastery.level(for: mastery)
        ZStack {
            Circle().stroke(Color.gray.opacity(0.2), lineWidth: 6)
            Circle()
                .trim(from: 0, to: mastery ?? 0)
                .stroke(level.color(theme), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(mastery.map { "\(Int(($0 * 100).rounded()))%" } ?? "New")
                .font(theme.text(.caption, weight: .bold))
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mastery.map { "Mastery \(Int(($0 * 100).rounded())) percent" } ?? "Not studied yet")
    }
}

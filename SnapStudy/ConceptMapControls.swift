import SwiftUI

/// Deck chips and the "Cross-course only" switch above the map.
struct ConceptMapFilterBar: View {
    @Environment(\.theme) private var theme
    let decks: [(id: String, title: String)]
    @Binding var deckFilter: Set<String>?
    @Binding var crossCourseOnly: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All decks", isOn: deckFilter == nil) { deckFilter = nil }
                ForEach(decks, id: \.id) { deck in
                    chip(deck.title, isOn: deckFilter?.contains(deck.id) ?? false) { toggle(deck.id) }
                }
                Divider().frame(height: 20)
                chip("Cross-course only", isOn: crossCourseOnly) { crossCourseOnly.toggle() }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    /// Tapping a deck adds it to the filter or takes it out. An empty filter means all decks.
    private func toggle(_ id: String) {
        var chosen = deckFilter ?? []
        if chosen.contains(id) { chosen.remove(id) } else { chosen.insert(id) }
        deckFilter = chosen.isEmpty ? nil : chosen
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(theme.text(.subheadline))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isOn ? theme.decoration.opacity(0.25) : Color.gray.opacity(0.12), in: Capsule())
                .foregroundStyle(isOn ? theme.textAccent : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A small key to the colors and the dashed cross-course lines.
struct ConceptMapLegend: View {
    @Environment(\.theme) private var theme
    @State private var expanded = true

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
        } label: {
            if expanded {
                VStack(alignment: .leading, spacing: 4) {
                    row(MasteryLevel.weak.color(theme), "Weak")
                    row(MasteryLevel.learning.color(theme), "Learning")
                    row(MasteryLevel.strong.color(theme), "Strong")
                    row(MasteryLevel.unstudied.color(theme), "Not studied")
                    HStack(spacing: 6) {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: 5))
                            path.addLine(to: CGPoint(x: 18, y: 5))
                        }
                        .stroke(theme.decoration, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: 18, height: 10)
                        Text("Links two courses")
                    }
                }
            } else {
                Label("Key", systemImage: "info.circle")
            }
        }
        .buttonStyle(.plain)
        .font(theme.text(.caption2))
        .foregroundStyle(.secondary)
        .padding(8)
        .background(theme.isClassic ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(theme.surface),
                    in: RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel(expanded
            ? "Key: red is weak, orange is learning, green is strong, gray is not studied. Dashed lines link two courses."
            : "Show key")
    }

    private func row(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color.opacity(theme.isClassic ? ConceptMapCanvas.dotOpacity : 0.9)).frame(width: 10, height: 10)
            Text(text)
        }
    }
}

/// The accessible list version of the map, weakest concepts first.
/// It works fully with VoiceOver and is a fallback if the map misbehaves in a demo.
struct ConceptListView: View {
    @Environment(\.theme) private var theme
    let map: ConceptMap
    let cardsById: [String: Card]
    let deckTitles: [String: String]
    let deckFilter: Set<String>?
    @Binding var selectedId: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Side by side normally; at the largest text sizes the percentage moves under the name.
    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        let rows = ConceptMapQueries.weakestFirst(map, cardsById: cardsById)
            .filter { ConceptMapQueries.isVisible($0.node, deckFilter: deckFilter) }
        List(rows, id: \.node.id) { row in
            Button {
                selectedId = row.node.id
            } label: {
                rowLayout {
                    Circle()
                        .fill(ConceptMastery.level(for: row.mastery).color(theme))
                        .frame(width: 12, height: 12)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.node.name)
                            .foregroundStyle(.primary)
                        Text(row.node.deckIds.compactMap { deckTitles[$0] }.joined(separator: ", "))
                            .font(theme.text(.caption))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(row.mastery.map { "\(Int(($0 * 100).rounded()))%" } ?? "New")
                        .font(theme.text(.subheadline).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(row.node.name), \(masteryDescription(row.mastery))")
            .accessibilityHint("Opens the concept's cards and study options.")
        }
        .listStyle(.plain)
    }

    private func masteryDescription(_ mastery: Double?) -> String {
        guard let mastery else { return "not studied yet" }
        let percent = Int((mastery * 100).rounded())
        switch ConceptMastery.level(for: mastery) {
        case .weak: return "weak, \(percent) percent"
        case .learning: return "learning, \(percent) percent"
        case .strong: return "strong, \(percent) percent"
        case .unstudied: return "not studied yet"
        }
    }
}

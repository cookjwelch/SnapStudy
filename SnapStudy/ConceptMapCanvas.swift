import SwiftUI

/// Draws the concept map in an Obsidian-like style and handles touch:
/// pinch to zoom, drag the background to pan, double tap to reset, drag a dot
/// to move and pin it, and tap a dot to highlight it and its neighbors.
struct ConceptMapCanvas: View {
    @Environment(\.theme) private var theme
    let map: ConceptMap
    let cardsById: [String: Card]
    @Binding var selectedId: String?
    /// Only concepts from these decks stay bright. nil shows every deck.
    var deckFilter: Set<String>? = nil
    /// Dims every link except the ones between different courses.
    var crossCourseOnly = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var layout: ForceLayout
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var zoomAtGestureStart: CGFloat?
    @State private var panAtGestureStart: CGSize?
    @State private var draggedIndex: Int?
    /// The fitted box, frozen once the layout settles, so dragging a dot
    /// doesn't make the whole view jump.
    @State private var frozenBounds: CGRect?

    /// Each concept's neighbors, for highlighting.
    private let neighbors: [String: Set<String>]

    static let minZoom: CGFloat = 0.5
    static let maxZoom: CGFloat = 3
    /// Makes the map a bit taller than wide to suit a portrait phone. Tuned on a
    /// test graph: stronger values push dots against the sides.
    static let verticalStretch: CGFloat = 1.4
    /// How strong the mastery colors are. Below 1 keeps the map soft, like Obsidian.
    static let dotOpacity: Double = 0.55

    init(map: ConceptMap, cardsById: [String: Card], selectedId: Binding<String?>,
         deckFilter: Set<String>? = nil, crossCourseOnly: Bool = false) {
        self.map = map
        self.cardsById = cardsById
        _selectedId = selectedId
        self.deckFilter = deckFilter
        self.crossCourseOnly = crossCourseOnly

        let index = Dictionary(uniqueKeysWithValues: map.nodes.enumerated().map { ($1.id, $0) })
        var neighbors: [String: Set<String>] = [:]
        var edges: [(Int, Int)] = []
        for link in map.links {
            guard let a = index[link.from], let b = index[link.to] else { continue }
            edges.append((a, b))
            neighbors[link.from, default: []].insert(link.to)
            neighbors[link.to, default: []].insert(link.from)
        }
        self.neighbors = neighbors

        // Obsidian style: dot size grows with the number of connections.
        let items = map.nodes.map { node in
            (id: node.id, name: node.name, radius: ForceLayout.radius(forLinkCount: neighbors[node.id]?.count ?? 0))
        }
        var layout = ForceLayout(
            items: items, edges: edges,
            size: ForceLayout.worldSize(nodeCount: map.nodes.count, verticalStretch: Self.verticalStretch))
        layout.verticalStretch = Self.verticalStretch
        _layout = State(initialValue: layout)
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Canvas { canvas, _ in
                draw(in: &canvas, size: size)
            }
            // The animation driver: each frame moves the layout one step until it
            // settles. It sits in the background so taps redraw the Canvas at once.
            .background {
                TimelineView(.animation(paused: layout.isSettled)) { context in
                    Color.clear.onChange(of: context.date) {
                        layout.step()
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(size: size))
            .simultaneousGesture(magnifyGesture)
            // Runs alongside the drag gesture, so single taps still select instantly.
            .simultaneousGesture(TapGesture(count: 2).onEnded { resetCamera() })
        }
        .onAppear {
            // With Reduce Motion on, show the settled map right away.
            if reduceMotion { layout.step(iterations: 1_000) }
        }
        .onChange(of: layout.isSettled, initial: true) { _, settled in
            if settled, frozenBounds == nil { frozenBounds = contentBounds }
        }
        .accessibilityElement()
        .accessibilityLabel("Concept map with \(map.nodes.count) concepts and \(map.links.count) connections")
        .accessibilityHint("Switch to List at the top to browse concepts with VoiceOver.")
    }

    // MARK: - Camera

    /// Room kept at the screen edges so labels near the edge aren't cut off.
    private static let fitMargin = CGSize(width: 60, height: 40)

    /// The box around all the dots. At zoom 1 this box fits the screen.
    private var contentBounds: CGRect {
        if let frozenBounds { return frozenBounds }
        let box = layout.nodes.reduce(CGRect.null) { box, node in
            box.union(CGRect(x: node.position.x - node.radius, y: node.position.y - node.radius,
                             width: node.radius * 2, height: node.radius * 2))
        }
        return box.isNull ? CGRect(origin: .zero, size: layout.size) : box
    }

    /// Where the camera is for one screen size: worked out once, then reused for
    /// every point, so drawing a 120-concept map doesn't re-measure it hundreds of times.
    private struct Camera {
        let scale: CGFloat
        let center: CGPoint
        let size: CGSize
        let pan: CGSize

        func toScreen(_ point: CGPoint) -> CGPoint {
            CGPoint(x: size.width / 2 + (point.x - center.x) * scale + pan.width,
                    y: size.height / 2 + (point.y - center.y) * scale + pan.height)
        }

        func toWorld(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - size.width / 2 - pan.width) / scale + center.x,
                    y: (point.y - size.height / 2 - pan.height) / scale + center.y)
        }
    }

    private func camera(for size: CGSize) -> Camera {
        let box = contentBounds
        let fit = min((size.width - 2 * Self.fitMargin.width) / max(box.width, 1),
                      (size.height - 2 * Self.fitMargin.height) / max(box.height, 1))
        return Camera(scale: max(fit, 0.05) * zoom, center: CGPoint(x: box.midX, y: box.midY),
                      size: size, pan: pan)
    }

    private func resetCamera() {
        withAnimation(.easeInOut(duration: 0.25)) {
            zoom = 1
            pan = .zero
        }
    }

    /// The dot under a touch, with a little extra room so small dots are easy to hit.
    private func hitTest(_ location: CGPoint, size: CGSize) -> Int? {
        let cam = camera(for: size)
        let s = cam.scale
        var best: (index: Int, distance: CGFloat)?
        for (index, node) in layout.nodes.enumerated()
        where ConceptMapQueries.isVisible(map.nodes[index], deckFilter: deckFilter) {
            let center = cam.toScreen(node.position)
            let distance = hypot(center.x - location.x, center.y - location.y)
            let reach = max(node.radius * s, 4) + 12
            if distance <= reach, distance < (best?.distance ?? .infinity) {
                best = (index, distance)
            }
        }
        return best?.index
    }

    // MARK: - Gestures

    /// One gesture handles taps, dot drags and panning. A touch that barely moves
    /// is a tap, which selects right away (SwiftUI's own tap gesture waits to rule
    /// out a double tap first, which made selection feel late).
    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let moved = hypot(value.translation.width, value.translation.height)
                // Decide once per touch, after it moves a little: move a dot or pan.
                if draggedIndex == nil, panAtGestureStart == nil, moved > 4 {
                    if let index = hitTest(value.startLocation, size: size) {
                        draggedIndex = index
                    } else {
                        panAtGestureStart = pan
                    }
                }
                if let index = draggedIndex {
                    // Dragging a dot moves it and pins it in place.
                    layout.nodes[index].position = camera(for: size).toWorld(value.location)
                    layout.nodes[index].pinned = true
                } else if let start = panAtGestureStart {
                    pan = CGSize(width: start.width + value.translation.width,
                                 height: start.height + value.translation.height)
                }
            }
            .onEnded { value in
                if draggedIndex == nil, panAtGestureStart == nil {
                    handleTap(at: value.location, size: size)
                }
                draggedIndex = nil
                panAtGestureStart = nil
            }
    }

    private func handleTap(at location: CGPoint, size: CGSize) {
        if let hit = hitTest(location, size: size) {
            let id = layout.nodes[hit].id
            selectedId = selectedId == id ? nil : id
        } else {
            selectedId = nil
        }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomAtGestureStart ?? zoom
                zoomAtGestureStart = start
                zoom = min(max(start * value.magnification, Self.minZoom), Self.maxZoom)
            }
            .onEnded { _ in zoomAtGestureStart = nil }
    }

    // MARK: - Drawing

    private func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let cam = camera(for: size)
        let s = cam.scale
        let nodes = map.nodes
        let highlighted: Set<String>? = selectedId.map { neighbors[$0, default: []].union([$0]) }

        // Links: thin and light, cross-course ones dashed in the accent color.
        for (a, b) in layout.edges {
            let idA = nodes[a].id, idB = nodes[b].id
            var path = Path()
            path.move(to: cam.toScreen(layout.nodes[a].position))
            path.addLine(to: cam.toScreen(layout.nodes[b].position))
            let touchesSelection = idA == selectedId || idB == selectedId
            let crossCourse = Set(nodes[a].deckIds).isDisjoint(with: nodes[b].deckIds)
            let filteredOut = !ConceptMapQueries.isVisible(nodes[a], deckFilter: deckFilter)
                || !ConceptMapQueries.isVisible(nodes[b], deckFilter: deckFilter)
                || (crossCourseOnly && !crossCourse)
            let dimmed = filteredOut || (highlighted != nil && !touchesSelection)
            if crossCourse {
                canvas.stroke(path, with: .color(theme.decoration.opacity(dimmed ? 0.1 : 0.8)),
                              style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
            } else {
                canvas.stroke(path, with: .color(.gray.opacity(dimmed ? 0.06 : (touchesSelection ? 0.7 : 0.3))),
                              lineWidth: touchesSelection ? 1.2 : 0.8)
            }
        }

        // Labels fade in as the dots spread apart on screen, like Obsidian.
        // Small maps show them at the fit zoom; big maps need a pinch first.
        let spacing = (layout.size.width * layout.size.height / CGFloat(max(nodes.count, 1))).squareRoot() * 0.8 * s
        // A short ramp, so labels are either hidden or clearly readable, not faint.
        let labelOpacity = min(max((spacing - 40) / 12, 0), 1)

        var labels: [(index: Int, center: CGPoint, radius: CGFloat, opacity: CGFloat)] = []
        for (index, node) in layout.nodes.enumerated() {
            let concept = nodes[index]
            let center = cam.toScreen(node.position)
            let radius = max(node.radius * s, 2.5)
            let isVisible = ConceptMapQueries.isVisible(concept, deckFilter: deckFilter)
            let isHighlighted = isVisible && (highlighted?.contains(concept.id) ?? true)
            let level = ConceptMastery.level(for: ConceptMastery.mastery(of: concept.cardIds, in: cardsById))

            let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                             width: radius * 2, height: radius * 2))
            // Soft, Obsidian-like colors. The selected dot is drawn at full strength.
            let strength: Double = concept.id == selectedId ? 1 : (isHighlighted ? (theme.isClassic ? Self.dotOpacity : 0.9) : 0.12)
            canvas.fill(dot, with: .color(level.color(theme).opacity(strength)))
            if concept.id == selectedId {
                let ring = Path(ellipseIn: CGRect(x: center.x - radius - 3, y: center.y - radius - 3,
                                                  width: radius * 2 + 6, height: radius * 2 + 6))
                canvas.stroke(ring, with: .color(.primary), lineWidth: 1.5)
            }

            // The selected concept and its neighbors always get labels.
            let opacity = highlighted.map { $0.contains(concept.id) ? 1 : 0 } ?? labelOpacity
            if opacity > 0.01, isVisible {
                labels.append((index, center, radius, opacity))
            }
        }

        // Place labels most important first (selected, then hubs with the most
        // links) and skip any label that would overlap one already placed.
        labels.sort { a, b in
            let aSelected = nodes[a.index].id == selectedId, bSelected = nodes[b.index].id == selectedId
            if aSelected != bSelected { return aSelected }
            return (neighbors[nodes[a.index].id]?.count ?? 0) > (neighbors[nodes[b.index].id]?.count ?? 0)
        }
        // Every dot counts as taken space, so labels never cover a dot.
        var placed: [CGRect] = layout.nodes.map { node in
            let center = cam.toScreen(node.position)
            let radius = max(node.radius * s, 2.5)
            return CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        }
        for label in labels {
            let resolved = canvas.resolve(
                Text(Self.shortName(nodes[label.index].name))
                    .font(theme.text(.caption2))
                    .foregroundStyle(theme.isClassic ? Color.primary.opacity(0.8) : theme.textPrimary)
            )
            let textSize = resolved.measure(in: CGSize(width: 200, height: 40))
            let origin = CGPoint(x: label.center.x - textSize.width / 2, y: label.center.y + label.radius + 2)
            let frame = CGRect(origin: origin, size: textSize)
            guard !placed.contains(where: { $0.insetBy(dx: -2, dy: -1).intersects(frame) }) else { continue }
            placed.append(frame)
            var labelContext = canvas
            labelContext.opacity = label.opacity
            labelContext.draw(resolved, in: frame)
        }
    }

    /// Labels are cut to 18 characters, ending in an ellipsis when shortened.
    static func shortName(_ name: String) -> String {
        name.count <= 18 ? name : String(name.prefix(17)) + "…"
    }
}

extension MasteryLevel {
    /// The map color for this level, from the current theme.
    func color(_ theme: Theme) -> Color {
        switch self {
        case .unstudied: theme.masteryNew
        case .weak: theme.masteryWeak
        case .learning: theme.masteryMid
        case .strong: theme.masteryStrong
        }
    }
}

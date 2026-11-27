#if DEBUG
import SwiftUI

/// Debug only: draws a hard-coded fake concept graph so the layout engine can be
/// checked before the real AI-built map exists. Opened from Settings > Labs.
struct ConceptMapDebugView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(DeckStore.self) private var store
    @State private var layout: ForceLayout?
    @State private var isBuilding = false
    @State private var buildStatus: String?
    private let graph = FakeConceptGraph()

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(paused: layout?.isSettled ?? true)) { context in
                Canvas { canvas, canvasSize in
                    guard let layout else { return }
                    draw(layout, in: &canvas, canvasSize: canvasSize)
                }
                // Each animation frame advances the layout a few steps until it settles.
                .onChange(of: context.date) {
                    layout?.step(iterations: 2)
                }
            }
        }
        .padding()
        // A2 check: run both AI passes on the real decks, save, and load back.
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Button(isBuilding ? "Building…" : "Build from my decks (debug)") {
                    Task { await buildRealMap() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isBuilding)
                if let buildStatus {
                    Text(buildStatus)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.bottom)
        }
        .onAppear { layout = makeLayout() }
        .navigationTitle("Layout Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Starts again from the same seeded positions, so it settles the same way.
            Button("Reset") { layout = makeLayout() }
        }
    }

    private func buildRealMap() async {
        isBuilding = true
        defer { isBuilding = false }
        let start = Date.now
        do {
            let map = try await ConceptMapBuilder.build(decks: store.decks, cards: store.cards) { progress in
                switch progress {
                case .readingDecks(let count): buildStatus = "Reading \(count) decks…"
                case .connecting: buildStatus = "Connecting ideas…"
                }
            }
            try await store.saveConceptMap(map)
            guard let loaded = try await store.loadConceptMap() else {
                buildStatus = "Saved, but loading it back found nothing."
                return
            }
            let crossCourse = loaded.links.filter { ConceptGraphCleaner.isCrossCourse($0, in: loaded.nodes) }
            let seconds = Int(Date.now.timeIntervalSince(start).rounded())
            buildStatus = "Built in \(seconds)s, saved and reloaded: \(loaded.nodes.count) concepts, \(loaded.links.count) links (\(crossCourse.count) cross-course)."

            // Details for the Xcode console.
            let names = Dictionary(uniqueKeysWithValues: loaded.nodes.map { ($0.id, $0.name) })
            print("CONCEPT MAP: \(loaded.nodes.map(\.name).joined(separator: ", "))")
            for link in crossCourse {
                print("CROSS-COURSE: \(names[link.from] ?? link.from) \(link.label) \(names[link.to] ?? link.to)")
            }
        } catch {
            print("😡 ERROR: \(error.localizedDescription) building the concept map")
            buildStatus = error.localizedDescription
        }
    }

    /// The layout runs in its own square "world" sized for the number of nodes.
    private func makeLayout() -> ForceLayout {
        var newLayout = ForceLayout(
            items: graph.nodes.map { (id: $0.id, name: $0.name, radius: ForceLayout.radius(forCardCount: $0.cards)) },
            edges: graph.edges,
            size: ForceLayout.worldSize(nodeCount: graph.nodes.count)
        )
        // With Reduce Motion on, skip the animation and show the settled map.
        if reduceMotion { newLayout.step(iterations: 1_000) }
        return newLayout
    }

    private func draw(_ layout: ForceLayout, in canvas: inout GraphicsContext, canvasSize: CGSize) {
        // Zoom to fit the nodes themselves (not the whole empty world), leaving room
        // at the edges for labels.
        let margin: CGFloat = 40
        let bounds = layout.nodes.reduce(CGRect.null) { box, node in
            box.union(CGRect(x: node.position.x - node.radius, y: node.position.y - node.radius,
                             width: node.radius * 2, height: node.radius * 2))
        }
        guard !bounds.isNull, bounds.width > 0, bounds.height > 0 else { return }
        let scale = min((canvasSize.width - 2 * margin) / bounds.width,
                        (canvasSize.height - 2 * margin) / bounds.height, 1.5)
        let offset = CGPoint(x: canvasSize.width / 2 - bounds.midX * scale,
                             y: canvasSize.height / 2 - bounds.midY * scale)
        func screen(_ point: CGPoint) -> CGPoint {
            CGPoint(x: offset.x + point.x * scale, y: offset.y + point.y * scale)
        }

        // Links first, so circles sit on top of them.
        for (a, b) in layout.edges {
            var path = Path()
            path.move(to: screen(layout.nodes[a].position))
            path.addLine(to: screen(layout.nodes[b].position))
            if graph.nodes[a].course != graph.nodes[b].course {
                canvas.stroke(path, with: .color(.accentColor), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            } else {
                canvas.stroke(path, with: .color(.gray.opacity(0.5)), lineWidth: 0.8)
            }
        }
        for (index, node) in layout.nodes.enumerated() {
            let center = screen(node.position)
            let radius = node.radius * scale
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            canvas.fill(Path(ellipseIn: rect), with: .color(graph.nodes[index].course.color.opacity(0.85)))
            // Labels stay at normal text size; only positions are scaled.
            canvas.draw(
                Text(String(graph.nodes[index].name.prefix(18))).font(.system(size: 9)),
                at: CGPoint(x: center.x, y: center.y + radius + 6)
            )
        }
    }
}

/// About 30 made-up MBA concepts from three courses, with a few links between courses.
private struct FakeConceptGraph {
    enum Course {
        case finance, marketing, operations
        var color: Color {
            switch self {
            case .finance: .blue
            case .marketing: .orange
            case .operations: .green
            }
        }
    }

    struct Node {
        let id: String
        let name: String
        let course: Course
        let cards: Int
    }

    let nodes: [Node]
    let edges: [(Int, Int)]

    init() {
        let finance = ["Net Present Value", "Discount Rate", "WACC", "Cost of Equity", "CAPM", "Beta",
                       "Free Cash Flow", "Terminal Value", "Bond Duration", "Yield to Maturity"]
        let marketing = ["Customer Lifetime Value", "Segmentation", "Targeting", "Positioning", "Brand Equity",
                         "Price Elasticity", "Churn Rate", "Acquisition Cost", "Marketing Mix", "Value Proposition"]
        let operations = ["Little's Law", "Throughput", "Bottleneck", "Inventory Turns", "Safety Stock",
                          "Lead Time", "Economic Order Quantity", "Capacity Utilization", "Six Sigma", "Process Flow"]

        var all: [Node] = []
        for (course, names) in [(Course.finance, finance), (.marketing, marketing), (.operations, operations)] {
            for (n, name) in names.enumerated() {
                all.append(Node(id: "k\(all.count)", name: name, course: course, cards: n % 6 + 1))
            }
        }
        nodes = all

        var links: [(Int, Int)] = [
            // Finance
            (0, 1), (0, 6), (0, 7), (1, 2), (2, 3), (3, 4), (4, 5), (6, 7), (8, 9), (1, 9),
            // Marketing
            (10, 16), (10, 17), (11, 12), (12, 13), (13, 14), (13, 19), (15, 18), (14, 19), (16, 17), (18, 19),
            // Operations
            (20, 21), (21, 22), (20, 25), (23, 24), (24, 25), (26, 23), (27, 22), (28, 29), (29, 21), (26, 24),
        ]
        // Cross-course links, drawn dashed.
        links += [(10, 0), (15, 0), (23, 6), (27, 2)]
        edges = links
    }
}
#endif

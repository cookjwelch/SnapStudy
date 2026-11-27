#if DEBUG
import SwiftUI

/// Debug only: draws a hard-coded fake concept graph so the layout engine can be
/// checked before the real AI-built map exists. Opened from Settings > Labs.
struct ConceptMapDebugView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var layout: ForceLayout?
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
        .onAppear { layout = makeLayout() }
        .navigationTitle("Layout Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Starts again from the same seeded positions, so it settles the same way.
            Button("Reset") { layout = makeLayout() }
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

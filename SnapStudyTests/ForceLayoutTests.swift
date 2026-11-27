import Testing
import CoreGraphics
@testable import SnapStudy

struct ForceLayoutTests {
    let size = CGSize(width: 600, height: 800)

    /// 30 nodes in 3 clusters of 10. Inside a cluster, nodes form a ring with a
    /// few extra links. Three links cross between clusters.
    func makeLayout() -> ForceLayout {
        var items: [(id: String, name: String, radius: CGFloat)] = []
        var edges: [(Int, Int)] = []
        for cluster in 0..<3 {
            let base = cluster * 10
            for n in 0..<10 {
                let index = base + n
                items.append((id: "k\(index)", name: "Concept \(cluster)-\(n)",
                              radius: ForceLayout.radius(forCardCount: n % 5 + 1)))
                edges.append((index, base + (n + 1) % 10))
            }
            edges.append((base, base + 5))
            edges.append((base + 2, base + 7))
        }
        edges += [(0, 10), (13, 25), (8, 21)]
        return ForceLayout(items: items, edges: edges, size: size)
    }

    func settled() -> ForceLayout {
        var layout = makeLayout()
        layout.step(iterations: 1_000)
        return layout
    }

    func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }

    @Test func settlesWithNoOverlappingNodes() {
        let layout = settled()
        #expect(layout.isSettled)
        for i in 0..<layout.nodes.count {
            for j in (i + 1)..<layout.nodes.count {
                let a = layout.nodes[i], b = layout.nodes[j]
                #expect(distance(a.position, b.position) >= a.radius + b.radius - 0.5,
                        "\(a.id) overlaps \(b.id)")
            }
        }
    }

    @Test func connectedNodesEndUpCloserThanUnconnectedOnes() {
        let layout = settled()
        let linked = Set(layout.edges.flatMap { [[$0.0, $0.1], [$0.1, $0.0]] })
        var linkedTotal: CGFloat = 0, linkedCount: CGFloat = 0
        var otherTotal: CGFloat = 0, otherCount: CGFloat = 0
        for i in 0..<layout.nodes.count {
            for j in (i + 1)..<layout.nodes.count {
                let d = distance(layout.nodes[i].position, layout.nodes[j].position)
                if linked.contains([i, j]) {
                    linkedTotal += d; linkedCount += 1
                } else {
                    otherTotal += d; otherCount += 1
                }
            }
        }
        #expect(linkedTotal / linkedCount < otherTotal / otherCount)
    }

    @Test func positionsStayFiniteAndInsideTheBounds() {
        let layout = settled()
        for node in layout.nodes {
            #expect(node.position.x.isFinite && node.position.y.isFinite)
            #expect(node.position.x >= node.radius - 0.001 && node.position.x <= size.width - node.radius + 0.001)
            #expect(node.position.y >= node.radius - 0.001 && node.position.y <= size.height - node.radius + 0.001)
        }
    }

    @Test func sameInputGivesSameOutput() {
        let first = settled().nodes.map(\.position)
        let second = settled().nodes.map(\.position)
        #expect(first == second)
    }

    @Test func nameHashIsStable() {
        // Known FNV-1a values, so the starting positions never change between launches.
        #expect(ForceLayout.fnv1a64("") == 0xcbf2_9ce4_8422_2325)
        #expect(ForceLayout.fnv1a64("a") == 0xaf63_dc4c_8601_ec8c)
    }
}

import Testing
import CoreGraphics
import Foundation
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

    @Test func biggestMapSettlesQuicklyEnoughToAnimate() {
        // 120 concepts (the cleaner's limit) in 12 clusters with ~200 links, sized
        // and stretched like the real map screen.
        var items: [(id: String, name: String, radius: CGFloat)] = []
        var edges: [(Int, Int)] = []
        for cluster in 0..<12 {
            for n in 0..<10 {
                let index = cluster * 10 + n
                items.append((id: "k\(index)", name: "Concept \(cluster)-\(n)", radius: ForceLayout.radius(forLinkCount: 3)))
                edges.append((index, cluster * 10 + (n + 1) % 10))
                if n % 2 == 0 { edges.append((index, cluster * 10 + (n + 4) % 10)) }
            }
            edges.append((cluster * 10, ((cluster + 1) % 12) * 10 + 5))
        }
        var layout = ForceLayout(items: items, edges: edges,
                                 size: ForceLayout.worldSize(nodeCount: 120, verticalStretch: 1.4))
        layout.verticalStretch = 1.4

        let start = Date.now
        var steps = 0
        while !layout.isSettled && steps < 1_000 {
            layout.step()
            steps += 1
        }
        let secondsPerStep = Date.now.timeIntervalSince(start) / Double(max(steps, 1))

        #expect(layout.isSettled)
        // The screen runs one step per frame, so this is how long the settling animation lasts.
        #expect(steps <= 150)
        // Generous even for a Debug build; a step must fit well inside a 60 fps frame on a phone.
        #expect(secondsPerStep < 0.05, "One step took \(secondsPerStep) seconds")
    }

    @Test func hubsAreClearlyBiggerThanLeaves() {
        #expect(ForceLayout.radius(forLinkCount: 1) == 6)
        #expect(ForceLayout.radius(forLinkCount: 3) == 10)
        #expect(ForceLayout.radius(forLinkCount: 6) == 16)
        #expect(ForceLayout.radius(forLinkCount: 9) == 16)   // capped
    }

    @Test func nameHashIsStable() {
        // Known FNV-1a values, so the starting positions never change between launches.
        #expect(ForceLayout.fnv1a64("") == 0xcbf2_9ce4_8422_2325)
        #expect(ForceLayout.fnv1a64("a") == 0xaf63_dc4c_8601_ec8c)
    }
}

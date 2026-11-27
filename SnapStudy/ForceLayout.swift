import Foundation
import CoreGraphics

/// A hand-written Fruchterman-Reingold force-directed graph layout.
///
/// Think of every node as a magnet that pushes the others away, and every link as
/// a spring that pulls its two ends together. A pull toward the center keeps clusters on
/// screen. Each step moves the nodes a little, limited by a "temperature" that
/// cools down every step, so the graph moves a lot at first and then settles.
///
/// This is a plain value type with no SwiftUI, so it can be unit tested.
struct ForceLayout {
    struct Node {
        var id: String
        var position: CGPoint
        var radius: CGFloat
        var pinned = false
    }

    var nodes: [Node]
    var edges: [(Int, Int)]
    var size: CGSize
    var temperature: CGFloat

    var isSettled: Bool { temperature < 0.5 }
    /// Above 1, the center pull is weaker up and down than sideways, so the
    /// graph settles taller than wide and fills a portrait phone screen.
    var verticalStretch: CGFloat = 1

    /// Space kept between two circles, on top of their radii.
    static let collisionPadding: CGFloat = 8
    /// The temperature is multiplied by this after every iteration.
    static let cooling: CGFloat = 0.95
    /// Pull toward the center, per point of distance. Tuned on a 30-node test graph:
    /// weaker values let nodes pile up against the edges.
    static let gravity: CGFloat = 0.6
    /// Nodes further apart than this many k don't push each other. This is the grid
    /// variant from the original Fruchterman-Reingold paper. Without it, hundreds of
    /// tiny far-away pushes add up and shove everything against the edges.
    static let repulsionCutoff: CGFloat = 2

    /// A square layout area that grows with the number of concepts (about 100 by 100
    /// points each). The map screen zooms this to fit, so it works on any phone.
    static func worldSize(nodeCount: Int, verticalStretch: CGFloat = 1) -> CGSize {
        let side = max(300, (CGFloat(max(nodeCount, 1)) * 100 * 100).squareRoot())
        let stretch = max(verticalStretch, 0.1).squareRoot()
        return CGSize(width: side / stretch, height: side * stretch)
    }

    init(nodes: [Node], edges: [(Int, Int)], size: CGSize) {
        self.nodes = nodes
        // Ignore links that point outside the node list or loop back to the same node.
        self.edges = edges.filter { $0.0 != $0.1 && nodes.indices.contains($0.0) && nodes.indices.contains($0.1) }
        self.size = size
        self.temperature = size.width / 10
    }

    /// Builds a layout whose starting positions come from each concept's name,
    /// so the same map always starts, and therefore settles, the same way.
    init(items: [(id: String, name: String, radius: CGFloat)], edges: [(Int, Int)], size: CGSize) {
        let nodes = items.map { item in
            Node(id: item.id,
                 position: Self.seededPosition(for: item.name, radius: item.radius, in: size),
                 radius: item.radius)
        }
        self.init(nodes: nodes, edges: edges, size: size)
    }

    /// Bigger concepts (more cards) get bigger circles, up to a limit.
    /// Used by the debug preview and the layout tests.
    static func radius(forCardCount count: Int) -> CGFloat {
        min(34, 14 + 3 * CGFloat(Double(max(count, 0)).squareRoot()))
    }

    /// Obsidian-style dots for the real map: small, and clearly bigger for concepts
    /// with more connections, so the hub ideas stand out. Grows 2 points per link,
    /// from 6 for one link up to 16 for the six-link maximum.
    static func radius(forLinkCount count: Int) -> CGFloat {
        min(16, 4 + 2 * CGFloat(max(count, 0)))
    }

    // MARK: - Simulation

    mutating func step(iterations: Int = 1) {
        for _ in 0..<iterations {
            guard !isSettled else { return }
            iterate()
        }
    }

    private mutating func iterate() {
        let count = nodes.count
        guard count > 0 else {
            temperature = 0
            return
        }

        // k is the ideal distance between nodes, based on how much room each one gets.
        let k = (size.width * size.height / CGFloat(count)).squareRoot() * 0.8
        var displacement = Array(repeating: CGVector.zero, count: count)

        // 1. Repulsion: nearby pairs of nodes push apart with force k² / distance.
        for i in 0..<count {
            for j in (i + 1)..<count {
                let (direction, distance) = Self.direction(from: nodes[j].position, to: nodes[i].position, tieBreak: i &* 31 &+ j)
                guard distance < Self.repulsionCutoff * k else { continue }
                let force = k * k / distance
                displacement[i].dx += direction.dx * force
                displacement[i].dy += direction.dy * force
                displacement[j].dx -= direction.dx * force
                displacement[j].dy -= direction.dy * force
            }
        }

        // 2. Attraction: every link pulls its ends together with force distance² / k.
        for (a, b) in edges {
            let (direction, distance) = Self.direction(from: nodes[a].position, to: nodes[b].position, tieBreak: a &* 31 &+ b)
            let force = distance * distance / k
            displacement[a].dx += direction.dx * force
            displacement[a].dy += direction.dy * force
            displacement[b].dx -= direction.dx * force
            displacement[b].dy -= direction.dy * force
        }

        // 3. Gravity: a pull toward the center that grows with distance, so clusters
        //    stay together and nothing drifts to the edges.
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        for i in 0..<count {
            let (direction, distance) = Self.direction(from: nodes[i].position, to: center, tieBreak: i)
            guard distance > 1 else { continue }
            let pull = Self.gravity * distance
            displacement[i].dx += direction.dx * pull
            displacement[i].dy += direction.dy * pull / verticalStretch
        }

        // 4. Move each node, but never further than the current temperature.
        for i in 0..<count where !nodes[i].pinned {
            let length = (displacement[i].dx * displacement[i].dx + displacement[i].dy * displacement[i].dy).squareRoot()
            guard length > 0, length.isFinite else { continue }
            let move = min(length, temperature)
            nodes[i].position.x += displacement[i].dx / length * move
            nodes[i].position.y += displacement[i].dy / length * move
            nodes[i].position = clamped(nodes[i].position, radius: nodes[i].radius)
        }

        // 5. Push apart any circles that still overlap.
        resolveCollisions()

        temperature *= Self.cooling
    }

    /// Pushes overlapping circles apart until each pair is separated by
    /// their radii plus the padding (or a pass limit is reached).
    private mutating func resolveCollisions() {
        for _ in 0..<10 {
            var movedAny = false
            for i in 0..<nodes.count {
                for j in (i + 1)..<nodes.count {
                    let needed = nodes[i].radius + nodes[j].radius + Self.collisionPadding
                    let (direction, distance) = Self.direction(from: nodes[j].position, to: nodes[i].position, tieBreak: i &* 31 &+ j)
                    guard distance < needed else { continue }

                    let overlap = needed - distance
                    // Pinned nodes stay put, so the other node takes the whole push.
                    let shareI: CGFloat = nodes[i].pinned ? 0 : (nodes[j].pinned ? 1 : 0.5)
                    let shareJ: CGFloat = nodes[j].pinned ? 0 : (nodes[i].pinned ? 1 : 0.5)
                    nodes[i].position.x += direction.dx * overlap * shareI
                    nodes[i].position.y += direction.dy * overlap * shareI
                    nodes[j].position.x -= direction.dx * overlap * shareJ
                    nodes[j].position.y -= direction.dy * overlap * shareJ
                    nodes[i].position = clamped(nodes[i].position, radius: nodes[i].radius)
                    nodes[j].position = clamped(nodes[j].position, radius: nodes[j].radius)
                    movedAny = true
                }
            }
            if !movedAny { return }
        }
    }

    // MARK: - Helpers

    /// The unit direction from one point to another, plus the distance (at least 0.01).
    /// If the points sit exactly on top of each other, a fixed direction based on
    /// `tieBreak` is used so the result is still deterministic.
    private static func direction(from start: CGPoint, to end: CGPoint, tieBreak: Int) -> (CGVector, CGFloat) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance >= 0.01 else {
            let angle = CGFloat(tieBreak % 360) * .pi / 180
            return (CGVector(dx: cos(angle), dy: sin(angle)), 0.01)
        }
        return (CGVector(dx: dx / distance, dy: dy / distance), distance)
    }

    /// Keeps a circle fully inside the layout area.
    private func clamped(_ point: CGPoint, radius: CGFloat) -> CGPoint {
        CGPoint(
            x: min(max(point.x, radius), max(radius, size.width - radius)),
            y: min(max(point.y, radius), max(radius, size.height - radius))
        )
    }

    // MARK: - Deterministic starting positions

    /// A starting position derived only from the concept's name.
    static func seededPosition(for name: String, radius: CGFloat, in size: CGSize) -> CGPoint {
        var generator = SplitMix64(seed: fnv1a64(name))
        let x = radius + generator.nextUnit() * max(0, size.width - 2 * radius)
        let y = radius + generator.nextUnit() * max(0, size.height - 2 * radius)
        return CGPoint(x: x, y: y)
    }

    /// FNV-1a: a simple hash that gives the same number for the same text on
    /// every launch. Swift's hashValue changes every launch, so it can't be used.
    static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash
    }
}

/// SplitMix64: a tiny random number generator that always produces the same
/// sequence for the same seed.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A number from 0 up to (not including) 1.
    mutating func nextUnit() -> CGFloat {
        CGFloat(Double(next() >> 11) / Double(UInt64(1) << 53))
    }
}

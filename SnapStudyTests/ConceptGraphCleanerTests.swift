import Testing
@testable import SnapStudy

struct ConceptGraphCleanerTests {
    func node(_ id: String, cards: [String], decks: [String] = ["d1"], name: String? = nil) -> ConceptNode {
        ConceptNode(id: id, name: name ?? "Concept \(id)", summary: "About \(id).", cardIds: cards, deckIds: decks)
    }

    // MARK: Pass 1 assembly

    @Test func assemblyMapsAliasesAndDropsEmptyConcepts() {
        let nodes = ConceptGraphCleaner.assembleNodes([
            (deckId: "finance", concepts: [
                ExtractedConcept(name: "NPV", summary: "Value today.", cardAliases: ["c1", " C2 ", "c2", "c99"]),
                ExtractedConcept(name: "Ghost", summary: "Only made-up ids.", cardAliases: ["c42"]),
            ], aliases: ["c1": "cardA", "c2": "cardB"]),
            (deckId: "marketing", concepts: [
                ExtractedConcept(name: "CLV", summary: "Customer value.", cardAliases: ["c1"]),
            ], aliases: ["c1": "cardX"]),
        ])
        #expect(nodes.map(\.id) == ["k1", "k2"])
        #expect(nodes[0].cardIds == ["cardA", "cardB"])   // c99 dropped, duplicate c2 dropped
        #expect(nodes[0].deckIds == ["finance"])
        #expect(nodes[1].name == "CLV")
        #expect(nodes[1].cardIds == ["cardX"])            // "Ghost" had no real cards
    }

    // MARK: Merges

    @Test func mergeKeepsIntoNameAndUnionsCards() {
        // Both concepts come from the same deck, so they really merge.
        let nodes = [node("k1", cards: ["a"], decks: ["d1"], name: "Keep Me"),
                     node("k2", cards: ["a", "b"], decks: ["d1"], name: "Merged Away")]
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: [ConceptMerge(into: "k1", from: ["k2"])], links: [])
        #expect(result.nodes.count == 1)
        #expect(result.nodes[0].name == "Keep Me")
        #expect(result.nodes[0].cardIds == ["a", "b"])
        #expect(result.nodes[0].deckIds == ["d1"])
    }

    @Test func crossCourseMergeBecomesASameIdeaLink() {
        // Finance and marketing both teach discounting: keep both, connect them.
        let nodes = [node("k1", cards: ["a"], decks: ["finance"], name: "Discount Rate"),
                     node("k2", cards: ["b"], decks: ["marketing"], name: "Discounting CLV")]
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: [ConceptMerge(into: "k1", from: ["k2"])], links: [])
        #expect(result.nodes.count == 2)
        #expect(result.links == [ConceptLink(from: "k2", to: "k1", label: ConceptGraphCleaner.sameIdeaLabel)])
        #expect(ConceptGraphCleaner.isCrossCourse(result.links[0], in: result.nodes))
    }

    @Test func mixedMergeMergesWithinDeckAndLinksAcrossDecks() {
        let nodes = [node("k1", cards: ["a"], decks: ["finance"]),
                     node("k2", cards: ["b"], decks: ["finance"]),
                     node("k3", cards: ["c"], decks: ["operations"])]
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: [ConceptMerge(into: "k1", from: ["k2", "k3"])], links: [])
        #expect(result.nodes.map(\.id) == ["k1", "k3"])
        #expect(result.nodes[0].cardIds == ["a", "b"])
        #expect(result.links.count == 1)
        #expect(result.links.first?.label == ConceptGraphCleaner.sameIdeaLabel)
    }

    @Test func mergesWithUnknownIdsOrLoopsAreIgnored() {
        let nodes = [node("k1", cards: ["a"]), node("k2", cards: ["b"]), node("k3", cards: ["c"])]
        let merges = [
            ConceptMerge(into: "k9", from: ["k1"]),        // unknown "into"
            ConceptMerge(into: "k1", from: ["k8", "k2"]),  // unknown "from" is skipped, k2 merges
            ConceptMerge(into: "k2", from: ["k1"]),        // would loop back, ignored
        ]
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: merges, links: [])
        #expect(result.nodes.map(\.id) == ["k1", "k3"])
        #expect(result.nodes[0].cardIds == ["a", "b"])
    }

    // MARK: Links

    @Test func linksAreRemappedAndCleaned() {
        let nodes = [node("k1", cards: ["a"]), node("k2", cards: ["b"]), node("k3", cards: ["c"])]
        let links = [
            ConceptLink(from: "k2", to: "k3", label: "drives"),   // becomes k1 to k3 after the merge
            ConceptLink(from: "k1", to: "k2", label: "self"),     // becomes k1 to k1, dropped
            ConceptLink(from: "k3", to: "k1", label: "reverse"),  // duplicate of k1 to k3, dropped
            ConceptLink(from: "k1", to: "k7", label: "unknown"),  // unknown id, dropped
        ]
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: [ConceptMerge(into: "k1", from: ["k2"])], links: links)
        #expect(result.links == [ConceptLink(from: "k1", to: "k3", label: "drives")])
    }

    @Test func eachNodeKeepsAtMostSixLinksWithCrossCourseFirst() {
        // Hub k0 in deck d1 links to 4 same-deck nodes, then 4 other-deck nodes.
        var nodes = [node("k0", cards: ["h"], decks: ["d1"])]
        var links: [ConceptLink] = []
        for i in 1...8 {
            nodes.append(node("k\(i)", cards: ["c\(i)"], decks: [i <= 4 ? "d1" : "d2"]))
            links.append(ConceptLink(from: "k0", to: "k\(i)", label: "relates to"))
        }
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: [], links: links)
        #expect(result.links.count == 6)
        let crossCourse = result.links.filter { ConceptGraphCleaner.isCrossCourse($0, in: result.nodes) }
        #expect(crossCourse.count == 4)   // all 4 cross-course links survive the cap
    }

    @Test func wholeMapKeepsAtMostTwoHundredLinks() {
        // 120 nodes in a chain plus extra hops gives far more than 200 links.
        let nodes = (0..<120).map { node("k\($0)", cards: ["c\($0)"]) }
        var links: [ConceptLink] = []
        for i in 0..<120 {
            for hop in 1...3 where i + hop < 120 {
                links.append(ConceptLink(from: "k\(i)", to: "k\(i + hop)", label: "next"))
            }
        }
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: [], links: links)
        #expect(result.links.count == 200)
    }

    @Test func mapKeepsAtMostOneHundredTwentyNodesDroppingSmallestOnes() {
        // 130 nodes; the 10 with one card should be the ones dropped.
        var nodes = (0..<120).map { node("k\($0)", cards: ["a\($0)", "b\($0)"]) }
        nodes += (120..<130).map { node("k\($0)", cards: ["a\($0)"]) }
        let links = [ConceptLink(from: "k0", to: "k125", label: "to a dropped node")]
        let result = ConceptGraphCleaner.clean(nodes: nodes, merges: [], links: links)
        #expect(result.nodes.count == 120)
        #expect(result.nodes.allSatisfy { $0.cardIds.count == 2 })
        #expect(result.links.isEmpty)   // links to dropped nodes go too
    }
}

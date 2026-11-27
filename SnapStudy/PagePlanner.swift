import Foundation

/// What to send to Gemini: the text of text-heavy pages, plus which pages
/// should go as images because they are mostly diagrams.
struct PagePlan: Equatable {
    let textMaterial: String
    let imagePageIndexes: [Int]
}

/// Decides how each page is sent to the AI.
/// A slide that is mostly a chart or diagram gives OCR almost nothing to read,
/// so the picture itself is sent instead and Gemini reads it.
/// Like the Scheduler, this is a pure function, so it is easy to unit test.
enum PagePlanner {
    /// Pages with less readable text than this are treated as diagrams.
    static let minTextCharacters = 80
    /// Images make requests slower and cost more, so only a few are sent.
    static let maxImages = 5

    static func plan(pageTexts: [String]) -> PagePlan {
        var imageIndexes: [Int] = []
        var sections: [String] = []

        for (index, text) in pageTexts.enumerated() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let pageNumber = index + 1

            if trimmed.count < minTextCharacters && imageIndexes.count < maxImages {
                // Keep any short labels too, since they help the AI read the diagram.
                imageIndexes.append(index)
                sections.append(trimmed.isEmpty
                    ? "--- Page \(pageNumber) (diagram, sent as image) ---"
                    : "--- Page \(pageNumber) (diagram, sent as image) ---\n\(trimmed)")
            } else if !trimmed.isEmpty {
                sections.append("--- Page \(pageNumber) ---\n\(trimmed)")
            }
        }

        return PagePlan(textMaterial: sections.joined(separator: "\n\n"), imagePageIndexes: imageIndexes)
    }
}

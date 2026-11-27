import UIKit
import PDFKit

enum PDFImportError: LocalizedError {
    case unreadable
    case locked
    case empty

    var errorDescription: String? {
        switch self {
        case .unreadable: "Couldn't read that PDF. It may be damaged."
        case .locked: "That PDF is password protected. Unlock it and try again."
        case .empty: "That PDF has no pages."
        }
    }
}

/// Turns a PDF into pages for the deck pipeline using Apple's PDFKit.
/// Each page becomes an image (for the thumbnail and, if needed, OCR), and the
/// PDF's built-in text is kept when it has some, so OCR can be skipped.
enum PDFPageRenderer {
    /// Keeps imports quick. Gemini only reads about 15,000 characters anyway.
    static let maxPages = 20

    struct Import {
        let pages: [ScannedPage]
        let wasTrimmed: Bool   // true if the PDF had more than maxPages pages
    }

    static func pages(from url: URL) throws -> Import {
        guard let document = PDFDocument(url: url) else { throw PDFImportError.unreadable }
        guard !document.isLocked else { throw PDFImportError.locked }
        guard document.pageCount > 0 else { throw PDFImportError.empty }

        var pages: [ScannedPage] = []
        for index in 0..<min(document.pageCount, maxPages) {
            guard let page = document.page(at: index) else { continue }

            // Draw the page about 1600 pixels on its long side, sharp enough for OCR.
            let bounds = page.bounds(for: .mediaBox)
            let scale = 1600 / max(bounds.width, bounds.height, 1)
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let image = page.thumbnail(of: size, for: .mediaBox)

            // Slides exported from PowerPoint or Keynote carry real text. Scanned PDFs don't.
            let text = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            pages.append(ScannedPage(image: image, embeddedText: text.isEmpty ? nil : text))
        }
        return Import(pages: pages, wasTrimmed: document.pageCount > maxPages)
    }
}

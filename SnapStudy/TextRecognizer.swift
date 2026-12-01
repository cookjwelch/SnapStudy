import UIKit
import Vision

/// Reads text from page images using Apple's on-device Vision framework.
enum TextRecognizer {

    /// The text of each page, in order. A PDF page that already contains text
    /// uses it directly; photos, scans and image-only PDFs go through OCR.
    static func pageTexts(for pages: [ScannedPage]) async throws -> [String] {
        var texts: [String] = []
        for page in pages {
            if let embedded = page.embeddedText {
                texts.append(embedded)
            } else {
                texts.append(try await recognize(page.image.preparedForOCR()))
            }
        }
        return texts
    }

    private static func recognize(_ image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else { return "" }

        // Swift Vision API (iOS 18+). Runs fully on device, no network needed.
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let observations = try await request.perform(on: cgImage)
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}

extension UIImage {
    /// Redraws the image upright (fixes photo orientation) and caps its size,
    /// which keeps OCR fast without hurting accuracy on slides and handouts.
    func preparedForOCR(maxDimension: CGFloat = 2000) -> UIImage {
        let longest = max(size.width, size.height)
        let scale = longest > maxDimension ? maxDimension / longest : 1
        let target = CGSize(width: size.width * scale, height: size.height * scale)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Opaque, on white: a PNG with a transparent background otherwise turns black,
        // and dark text on it can't be read.
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

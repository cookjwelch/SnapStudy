import Testing
import UIKit
@testable import SnapStudy

/// Bugs found in the 2026-11-30 QA pass, kept fixed.
struct QAFixesTests {
    /// The Sassy tone used to be saved as "Sassy Teacher". That setting still opens as Sassy.
    @Test func oldSassyTeacherSettingStillMeansSassy() {
        #expect(ColdCallTone(rawValue: "Sassy Teacher") == .sassy)
        #expect(ColdCallTone(rawValue: "Sassy") == .sassy)
        #expect(ColdCallTone(rawValue: "Supportive") == .supportive)
        #expect(ColdCallTone(rawValue: "Socratic") == .socratic)
        #expect(ColdCallTone(rawValue: "Tough Professor") == nil)
        for tone in ColdCallTone.allCases {
            #expect(ColdCallTone(rawValue: tone.rawValue) == tone)
        }
    }

    /// A PNG with a transparent background is flattened onto white before text
    /// recognition, so dark text stays readable instead of sitting on black.
    @Test func transparentImagesBecomeWhiteForTextRecognition() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let transparent = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).image { _ in
            UIColor.black.setFill()
            UIRectFill(CGRect(x: 10, y: 10, width: 4, height: 4))
        }
        let prepared = transparent.preparedForOCR()
        let corner = try #require(pixel(of: prepared, x: 0, y: 0))
        #expect(corner.red > 0.95 && corner.green > 0.95 && corner.blue > 0.95)
        let mark = try #require(pixel(of: prepared, x: 11, y: 11))
        #expect(mark.red < 0.05)
    }

    private func pixel(of image: UIImage, x: Int, y: Int) -> (red: CGFloat, green: CGFloat, blue: CGFloat)? {
        guard let cgImage = image.cgImage else { return nil }
        var data = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(cgImage, in: CGRect(x: -x, y: y - cgImage.height + 1, width: cgImage.width, height: cgImage.height))
        return (CGFloat(data[0]) / 255, CGFloat(data[1]) / 255, CGFloat(data[2]) / 255)
    }

    /// About one card per page, from 12 up to 20, so a long lecture isn't a thin deck.
    @Test func longLecturesGetMoreCards() {
        #expect(CardGenerator.cardLimit(pageCount: 1) == 12)
        #expect(CardGenerator.cardLimit(pageCount: 15) == 15)
        #expect(CardGenerator.cardLimit(pageCount: 50) == 20)
    }

    /// Text past the limit is reported, never dropped silently.
    @Test func cutMaterialIsReported() {
        #expect(CardGenerator.coverage(ofCharacters: 20_000) == nil)
        #expect(CardGenerator.coverage(ofCharacters: CardGenerator.maxInputCharacters) == nil)
        let coverage = CardGenerator.coverage(ofCharacters: CardGenerator.maxInputCharacters * 2)
        #expect(coverage == 0.5)
    }
}

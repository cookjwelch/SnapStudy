import Testing
import Foundation
@testable import SnapStudy

struct SpeechAudioTests {
    let rate = 24_000.0

    /// Half a second of a loud tone followed by `noiseSeconds` of faint hiss.
    func speechThenHiss(noiseSeconds: Double) -> [Float] {
        let tone = (0..<12_000).map { Float(sin(Double($0) * 0.2)) * 0.5 }
        let hiss = (0..<Int(rate * noiseSeconds)).map { $0.isMultiple(of: 2) ? Float(0.002) : Float(-0.002) }
        return tone + hiss
    }

    @Test func pcmBytesBecomeSamplesAndAnOddByteIsIgnored() {
        let data = Data([0x00, 0x40, 0x00, 0xC0, 0x7F])   // 16384, -16384, then a stray byte
        #expect(SpeechAudio.samples(fromPCM16: data) == [0.5, -0.5])
    }

    @Test func quietNoiseAfterTheLastWordIsCut() {
        let samples = speechThenHiss(noiseSeconds: 1)
        let cleaned = SpeechAudio.cleaned(samples, sampleRate: rate, isStart: false, isEnd: true)
        // The speech (12,000 samples) plus at most the short pause is kept.
        #expect(cleaned.count <= 12_000 + Int(rate * SpeechAudio.tailPadding))
        #expect(cleaned.count >= 12_000 - Int(rate * 0.01))
    }

    @Test func theLastPieceFadesToSilence() {
        let cleaned = SpeechAudio.cleaned(speechThenHiss(noiseSeconds: 0), sampleRate: rate, isStart: false, isEnd: true)
        #expect(cleaned.last == 0)
    }

    @Test func theFirstPieceFadesInButKeepsItsLength() {
        let samples = [Float](repeating: 0.5, count: 1_000)
        let cleaned = SpeechAudio.cleaned(samples, sampleRate: rate, isStart: true, isEnd: false)
        #expect(cleaned.count == 1_000)
        #expect(cleaned.first == 0)
        #expect(cleaned.last == 0.5)
    }

    @Test func middlePiecesAreUntouched() {
        let samples = speechThenHiss(noiseSeconds: 0.5)
        #expect(SpeechAudio.cleaned(samples, sampleRate: rate, isStart: false, isEnd: false) == samples)
    }
}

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

    @Test func aShortSoftBurstAfterThePauseIsCut() {
        // What the voice sends: the last word, a quiet pause, then a soft burst
        // (about -34 dB for 60 ms), then near silence.
        let word = (0..<12_000).map { Float(sin(Double($0) * 0.2)) * 0.5 }
        let pause = [Float](repeating: 0.0005, count: Int(rate * 0.15))
        let burst = (0..<Int(rate * 0.06)).map { $0.isMultiple(of: 2) ? Float(0.02) : Float(-0.02) }
        let silence = [Float](repeating: 0, count: Int(rate * 0.2))
        let cleaned = SpeechAudio.cleaned(word + pause + burst + silence, sampleRate: rate, isStart: false, isEnd: true)
        #expect(cleaned.count <= word.count + Int(rate * SpeechAudio.tailPadding))
    }

    @Test func aQuietFinalWordAfterAPauseIsKept() {
        // A quiet but real last word (about -27 dB) must not be cut off.
        let word = (0..<12_000).map { Float(sin(Double($0) * 0.2)) * 0.5 }
        let pause = [Float](repeating: 0, count: Int(rate * 0.15))
        let softWord = (0..<Int(rate * 0.2)).map { Float(sin(Double($0) * 0.2)) * 0.06 }
        let cleaned = SpeechAudio.cleaned(word + pause + softWord, sampleRate: rate, isStart: false, isEnd: true)
        #expect(cleaned.count >= word.count + pause.count + softWord.count - Int(rate * 0.01))
    }

    @Test func aStreamedTailWithNoWordsIsDropped() {
        // The held-back end of a streamed line: the words already played, only static is left.
        let staticOnly = (0..<Int(rate * 0.35)).map { $0.isMultiple(of: 2) ? Float(0.02) : Float(-0.02) }
        let tail = SpeechAudio.cleaned(staticOnly, sampleRate: rate, isStart: false, isEnd: true, keepIfNoWords: false)
        #expect(tail.count <= Int(rate * SpeechAudio.fadeOut))
        #expect(tail.last == 0)
        // A whole line is never dropped, even if it is quiet.
        #expect(SpeechAudio.cleaned(staticOnly, sampleRate: rate, isStart: true, isEnd: true).count == staticOnly.count)
    }
}

struct StreamAssemblerTests {
    let rate = 24_000.0

    func tone(_ seconds: Double, amplitude: Float = 0.5) -> [Float] {
        (0..<Int(rate * seconds)).map { Float(sin(Double($0) * 0.2)) * amplitude }
    }

    func hiss(_ seconds: Double) -> [Float] {
        (0..<Int(rate * seconds)).map { $0.isMultiple(of: 2) ? Float(0.02) : Float(-0.02) }
    }

    /// Splits audio into 70 ms pieces, like the voice stream.
    func chunks(_ samples: [Float]) -> [[Float]] {
        stride(from: 0, to: samples.count, by: 1_680).map { Array(samples[$0..<min($0 + 1_680, samples.count)]) }
    }

    func play(_ samples: [Float]) -> [[Float]] {
        var assembler = StreamAssembler(sampleRate: rate, holdBackSeconds: 0.6)
        var pieces = chunks(samples).compactMap { assembler.add($0) }
        pieces.append(assembler.finish())
        return pieces
    }

    @Test func nothingIsLostOrDuplicatedInTheMiddle() {
        let speech = tone(2)
        let played = play(speech).flatMap { $0 }
        // Everything up to the last word is kept, in order.
        #expect(Array(played.prefix(24_000)).dropFirst(200) == Array(speech.prefix(24_000)).dropFirst(200))
    }

    @Test func staticAfterTheLastWordIsGoneAndTheLineEndsSilent() {
        // A word, a pause, then static longer than the hold-back window.
        let pieces = play(tone(1.5) + [Float](repeating: 0.0005, count: Int(rate * 0.15)) + hiss(0.8))
        let check = SpeechAudio.check(pieces: pieces, sampleRate: rate)
        #expect(check.lastSample == 0)
        #expect(check.worstJoin < 10)
    }

    @Test func checkFlagsANoisyEndingAndAHardCut() {
        let noisy = SpeechAudio.check(pieces: [tone(1) + hiss(0.3)], sampleRate: rate)
        #expect(!noisy.soundsClean)
        let clean = SpeechAudio.check(pieces: [SpeechAudio.cleaned(tone(1), sampleRate: rate, isStart: true, isEnd: true)],
                                      sampleRate: rate)
        #expect(clean.lastSample == 0)
    }
}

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
        // Real clips end with silence after the last word.
        let ending = [Float](repeating: 0, count: Int(rate * 0.3))
        let cleaned = SpeechAudio.cleaned(word + pause + softWord + ending, sampleRate: rate, isStart: false, isEnd: true)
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

    @Test func aLoudBurstAtTheVeryEndAfterSilenceIsCut() {
        // The pattern measured on whole clips: speech, about 0.2 s of near silence
        // (-66 dB), then a burst getting louder (to about -4 dB) right up to the last sample.
        let word = (0..<12_000).map { Float(sin(Double($0) * 0.2)) * 0.5 }
        let silence = [Float](repeating: 0.0005, count: Int(rate * 0.2))
        let burst = (0..<Int(rate * 0.2)).map { index -> Float in
            let loudness = 0.25 + 0.6 * Float(index) / Float(rate * 0.2)
            return index.isMultiple(of: 2) ? loudness : -loudness
        }
        let cleaned = SpeechAudio.cleaned(word + silence + burst, sampleRate: rate, isStart: true, isEnd: true)
        #expect(cleaned.count <= word.count + Int(rate * SpeechAudio.tailPadding))
        #expect(cleaned.last == 0)
    }

    @Test func speechThatRunsToTheEndIsNotTreatedAsABurst() {
        // No silence before the loud ending, so it is a word and stays.
        let word = (0..<12_000).map { Float(sin(Double($0) * 0.2)) * 0.5 }
        #expect(SpeechAudio.withoutTrailingBurst(word, sampleRate: rate).count == word.count)
    }

    @Test func aBurstWithAQuietMomentInsideIsStillCut() {
        let word = (0..<12_000).map { Float(sin(Double($0) * 0.2)) * 0.5 }
        let silence = [Float](repeating: 0.0005, count: Int(rate * 0.2))
        let loud = (0..<Int(rate * 0.08)).map { $0.isMultiple(of: 2) ? Float(0.4) : Float(-0.4) }
        let gap = [Float](repeating: 0, count: Int(rate * 0.02))
        let cleaned = SpeechAudio.cleaned(word + silence + loud + gap + loud, sampleRate: rate, isStart: true, isEnd: true)
        #expect(cleaned.count <= word.count + Int(rate * SpeechAudio.tailPadding))
    }
}

struct StreamAssemblerTests {
    let rate = 24_000.0

    func tone(_ seconds: Double) -> [Float] {
        (0..<Int(rate * seconds)).map { Float(sin(Double($0) * 0.2)) * 0.5 }
    }

    /// Plays audio through the assembler in 70 ms pieces, like the voice stream.
    func play(_ samples: [Float]) -> [[Float]] {
        var assembler = StreamAssembler(sampleRate: rate, holdBackSeconds: 0.6)
        var pieces = stride(from: 0, to: samples.count, by: 1_680)
            .map { Array(samples[$0..<min($0 + 1_680, samples.count)]) }
            .compactMap { assembler.add($0) }
        pieces.append(assembler.finish())
        return pieces
    }

    @Test func nothingIsLostOrDuplicatedInTheMiddle() {
        let speech = tone(2)
        let played = play(speech).flatMap { $0 }
        // Past the short fade-in, the first second plays exactly as it arrived.
        #expect(played[200..<24_000] == speech[200..<24_000])
    }

    @Test func theEndingIsTrimmedAndFadedLikeAWholeClip() {
        let speech = tone(1.5)
        let noise = (0..<Int(rate * 0.3)).map { $0.isMultiple(of: 2) ? Float(0.002) : Float(-0.002) }
        let played = play(speech + noise).flatMap { $0 }
        #expect(played.count <= speech.count + Int(rate * SpeechAudio.tailPadding))
        #expect(played.last == 0)
    }

    @Test func aShortLineIsHeldUntilTheEndAndStillPlays() {
        // Shorter than the hold-back window: nothing is ready early, all of it plays at the end.
        let pieces = play(tone(0.4))
        #expect(pieces.count == 1)
        #expect(pieces[0].count > 0)
    }

}

/// The natural voice's rate-limit safeguard.
struct VoiceQuotaTests {
    @Test func rateLimitErrorsAreRecognized() {
        // The text Firebase AI Logic gives for the voice model's rate limit.
        let quota = "internalError(underlying: BackendError(httpResponseCode: 429, message: \"You exceeded your current quota\", status: RPCStatus.resourceExhausted))"
        #expect(SpeechAudio.isQuotaExceeded(quota))
        #expect(SpeechAudio.isQuotaExceeded("Quota exceeded for metric: generate_requests_per_model"))
        #expect(!SpeechAudio.isQuotaExceeded("The request timed out."))
        #expect(!SpeechAudio.isQuotaExceeded("App attestation failed."))
    }

    @Test func theIPhoneVoiceIsUsedForAMinuteAfterARateLimit() {
        let hit = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(!SpeechAudio.stillOverQuota(since: nil, now: hit))
        #expect(SpeechAudio.stillOverQuota(since: hit, now: hit.addingTimeInterval(30)))
        #expect(!SpeechAudio.stillOverQuota(since: hit, now: hit.addingTimeInterval(61)))
    }
}

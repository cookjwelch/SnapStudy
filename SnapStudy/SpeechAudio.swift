import Foundation

/// Pure helpers that clean up the natural voice's audio before it plays.
/// No audio hardware involved, so they are unit tested.
enum SpeechAudio {
    /// Below this loudness (about -40 dB) a 10 ms slice counts as quiet.
    static let quietLevel: Float = 0.01
    /// Room left after the last word, so it doesn't sound clipped.
    static let tailPadding = 0.08
    static let fadeOut = 0.025
    static let fadeIn = 0.005

    /// 16-bit little-endian PCM to samples from -1 to 1. A stray odd byte is ignored.
    static func samples(fromPCM16 data: Data) -> [Float] {
        let count = data.count / 2
        var samples = [Float](repeating: 0, count: count)
        data.withUnsafeBytes { raw in
            for index in 0..<count {
                let value = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self))
                samples[index] = Float(value) / 32_768
            }
        }
        return samples
    }

    /// Smooths the edges of a piece of speech so it doesn't click or crackle.
    /// - `isStart`: fade in over a few milliseconds (the first piece of a line).
    /// - `isEnd`: drop the quiet noise after the last word, keep a short pause,
    ///   and fade out to silence (the last piece of a line).
    /// - `keepIfNoWords`: what to do with an end piece that has no words in it.
    ///   A whole line keeps it. The held-back tail of a streamed line, where the
    ///   words already played, drops it, because then it is only noise.
    static func cleaned(_ samples: [Float], sampleRate: Double, isStart: Bool, isEnd: Bool,
                        keepIfNoWords: Bool = true) -> [Float] {
        var result = samples
        if isEnd {
            // A tail with no words keeps just enough to fade smoothly to silence.
            let end = endOfSpeech(in: result, sampleRate: sampleRate)
                ?? (keepIfNoWords ? result.count : min(result.count, Int(sampleRate * fadeOut)))
            result = Array(result.prefix(end))
            applyFade(to: &result, length: Int(sampleRate * fadeOut), atEnd: true)
        }
        if isStart {
            applyFade(to: &result, length: Int(sampleRate * fadeIn), atEnd: false)
        }
        return result
    }

    /// A pause this long separates the last word from noise after it.
    static let pauseBeforeNoise = 0.1
    /// A sound only counts as a word if it gets this loud (about -30 dB). Words
    /// peak well above that; the static at the end of a clip measured -34 to -39 dB.
    static let softestWordPeak: Float = 0.0316

    /// Where to cut: shortly after the last real word. Quiet hiss, and soft static
    /// after a pause, are not words. Nil when the piece has no words at all.
    static func endOfSpeech(in samples: [Float], sampleRate: Double) -> Int? {
        let window = max(Int(sampleRate * 0.01), 1)
        let levels = stride(from: 0, to: samples.count, by: window).map { start -> Float in
            let end = min(start + window, samples.count)
            var sum: Float = 0
            for index in start..<end { sum += samples[index] * samples[index] }
            return (sum / Float(end - start)).squareRoot()
        }

        // Group the not-quiet slices into sounds separated by pauses.
        let pauseSlices = Int(pauseBeforeNoise / 0.01)
        var sounds: [(first: Int, last: Int, peak: Float)] = []
        for (slice, level) in levels.enumerated() where level >= quietLevel {
            if let current = sounds.last, slice - current.last <= pauseSlices {
                sounds[sounds.count - 1] = (current.first, slice, max(current.peak, level))
            } else {
                sounds.append((slice, slice, level))
            }
        }

        guard let lastWord = sounds.last(where: { $0.peak >= softestWordPeak }) else { return nil }
        let end = (lastWord.last + 1) * window
        return min(samples.count, end + Int(sampleRate * tailPadding))
    }

    private static func applyFade(to samples: inout [Float], length: Int, atEnd: Bool) {
        let length = min(length, samples.count)
        guard length > 0 else { return }
        for step in 0..<length {
            let gain = Float(step) / Float(length)
            let index = atEnd ? samples.count - 1 - step : step
            samples[index] *= gain
        }
    }
}

/// Turns a stream of audio pieces into what actually plays. The newest audio is
/// held back, so when the stream ends the whole ending can still be trimmed and
/// faded. Used by the natural voice and by the debug static check. Pure, tested.
struct StreamAssembler {
    let sampleRate: Double
    private let holdBack: Int
    private var held: [Float] = []
    private var isFirst = true

    init(sampleRate: Double, holdBackSeconds: Double) {
        self.sampleRate = sampleRate
        holdBack = Int(sampleRate * holdBackSeconds)
    }

    /// True until the first piece has been handed out.
    var nothingPlayedYet: Bool { isFirst }

    /// Adds newly arrived audio. Returns the part older than the held-back
    /// window, ready to play now, or nil if everything is still held back.
    mutating func add(_ samples: [Float]) -> [Float]? {
        held += samples
        guard held.count > holdBack else { return nil }
        let ready = Array(held.prefix(held.count - holdBack))
        held.removeFirst(ready.count)
        defer { isFirst = false }
        return SpeechAudio.cleaned(ready, sampleRate: sampleRate, isStart: isFirst, isEnd: false)
    }

    /// The cleaned ending, once the stream is over. If words already played,
    /// an ending with no words in it is only noise, so it shrinks to a short fade.
    mutating func finish() -> [Float] {
        defer { held = [] }
        return SpeechAudio.cleaned(held, sampleRate: sampleRate, isStart: isFirst, isEnd: true,
                                   keepIfNoWords: isFirst)
    }
}

extension SpeechAudio {
    /// The things that sound like static at the end of a line, measured on the
    /// exact samples that play.
    struct PlaybackCheck: Equatable {
        /// Loudest 10 ms slice in the last 150 ms, in dB. Quiet room tone is about -60.
        var tailPeakDecibels: Double
        /// The very last sample. Anything but (nearly) zero ends with a click.
        var lastSample: Float
        /// Biggest sudden jump where two pieces join, compared with the usual
        /// sample-to-sample change. Above about 10 is an audible click.
        var worstJoin: Double

        var soundsClean: Bool {
            tailPeakDecibels < -45 && abs(lastSample) < 0.001 && worstJoin < 10
        }
    }

    static func check(pieces: [[Float]], sampleRate: Double) -> PlaybackCheck {
        let played = pieces.flatMap { $0 }
        guard played.count > 1 else { return PlaybackCheck(tailPeakDecibels: -120, lastSample: 0, worstJoin: 0) }

        let window = max(Int(sampleRate * 0.01), 1)
        let tailStart = max(played.count - Int(sampleRate * 0.15), 0)
        var peak: Float = 0
        for start in stride(from: tailStart, to: played.count, by: window) {
            let end = min(start + window, played.count)
            var sum: Float = 0
            for index in start..<end { sum += played[index] * played[index] }
            peak = max(peak, (sum / Float(end - start)).squareRoot())
        }

        // How much the signal usually changes from one sample to the next.
        var total: Float = 0
        for index in 1..<played.count { total += abs(played[index] - played[index - 1]) }
        let usual = max(total / Float(played.count - 1), 0.000_01)
        var worst: Float = 0
        var join = 0
        for piece in pieces.dropLast() {
            join += piece.count
            guard join > 0, join < played.count else { continue }
            worst = max(worst, abs(played[join] - played[join - 1]))
        }

        return PlaybackCheck(tailPeakDecibels: Double(20 * log10(max(peak, 0.000_001))),
                             lastSample: played[played.count - 1],
                             worstJoin: Double(worst / usual))
    }
}

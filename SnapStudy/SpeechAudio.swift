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
    static func cleaned(_ samples: [Float], sampleRate: Double, isStart: Bool, isEnd: Bool) -> [Float] {
        var result = samples
        if isEnd {
            result = Array(result.prefix(endOfSpeech(in: result, sampleRate: sampleRate)))
            applyFade(to: &result, length: Int(sampleRate * fadeOut), atEnd: true)
        }
        if isStart {
            applyFade(to: &result, length: Int(sampleRate * fadeIn), atEnd: false)
        }
        return result
    }

    /// A pause this long separates the last word from noise after it.
    static let pauseBeforeNoise = 0.1
    /// Sound after that pause only counts as a word if it is this long or this loud
    /// (about -30 dB). Shorter, softer bursts are the static at the end of a clip.
    static let shortestWord = 0.15
    static let softestWordPeak: Float = 0.0316

    /// Where to cut: shortly after the last real word. Quiet hiss, and a short soft
    /// burst after a pause, are not words. A piece with no speech is kept as it is.
    static func endOfSpeech(in samples: [Float], sampleRate: Double) -> Int {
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

        let isWord = { (sound: (first: Int, last: Int, peak: Float)) in
            Double(sound.last - sound.first + 1) * 0.01 >= shortestWord || sound.peak >= softestWordPeak
        }
        guard let lastWord = sounds.last(where: isWord) else { return samples.count }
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

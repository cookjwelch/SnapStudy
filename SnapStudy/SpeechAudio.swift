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

    /// Where to cut: shortly after the last 10 ms slice that isn't quiet.
    /// A piece with no speech at all is kept as it is.
    static func endOfSpeech(in samples: [Float], sampleRate: Double) -> Int {
        let window = max(Int(sampleRate * 0.01), 1)
        var end = samples.count
        while end > 0 {
            let start = max(end - window, 0)
            var sum: Float = 0
            for index in start..<end { sum += samples[index] * samples[index] }
            if (sum / Float(end - start)).squareRoot() >= quietLevel {
                return min(samples.count, end + Int(sampleRate * tailPadding))
            }
            end = start
        }
        return samples.count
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

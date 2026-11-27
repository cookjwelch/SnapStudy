import AVFoundation
import FirebaseAILogic
import Observation

/// Labs (experimental): the professor speaks with a natural Gemini voice.
///
/// Each line is sent to a Gemini text-to-speech model, which reads it word for
/// word and returns the audio. (A Live conversation model was tried first, but
/// when handed a question it answered it instead of reading it.) Listening stays
/// with Apple's on-device recognizer, so the transcript, silence detection and
/// Hold to talk work the same as with the iPhone voice.
///
/// Any problem (no network, a slow reply, bad audio) means the iPhone voice reads
/// that line instead, so a cold call never stalls.
@Observable
final class NaturalSpeechIO: SpeechIO {
    /// Stable text-to-speech model from the Firebase AI Logic models page.
    static let modelName = "gemini-3.8-flash-tts"
    static let voiceName = "Charon"
    /// The model sends 16-bit PCM. 24 kHz is used when the reply doesn't say.
    nonisolated static let defaultSampleRate = 24_000.0
    /// After this many failed lines in a row, the iPhone voice takes over for good.
    static let failuresBeforeGivingUp = 2

    /// Listening, the live transcript, the level meter and the fallback voice.
    @ObservationIgnored private let system = SystemSpeechIO()

    private(set) var isSpeaking = false
    var liveTranscript: String { system.liveTranscript }
    var level: Double { system.level }
    var isListening: Bool { system.isListening }

    @ObservationIgnored private let model = FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(
        modelName: NaturalSpeechIO.modelName,
        generationConfig: GenerationConfig(
            responseModalities: [.audio],
            speechConfig: SpeechConfig(voiceName: NaturalSpeechIO.voiceName)
        ),
        requestOptions: RequestOptions(timeout: 8)
    )
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private var playerReady = false
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var requestTask: Task<SpokenAudio?, Never>?
    @ObservationIgnored private var playContinuation: CheckedContinuation<Void, Never>?

    /// The sample rate the player is wired for. It is rewired if a reply uses another one.
    @ObservationIgnored private var playerSampleRate = NaturalSpeechIO.defaultSampleRate

    /// One line of speech from the model.
    private struct SpokenAudio: Sendable {
        let data: Data
        let sampleRate: Double
    }

    private var useSystemVoice: Bool {
        !playerReady || failures >= Self.failuresBeforeGivingUp
    }

    // MARK: Session

    func requestPermissions() async -> Bool {
        await system.requestPermissions()
    }

    func begin() {
        system.begin()
        engine.attach(player)
        do {
            // The mixer converts the model's sample rate to the speaker's.
            let format = AVAudioFormat(standardFormatWithSampleRate: Self.defaultSampleRate, channels: 1)
            try engine.connectNode(player, to: engine.mainMixerNode, format: format)
            try engine.start()
            try player.playAudio()
            playerReady = true
        } catch {
            print("😡 ERROR: \(error.localizedDescription) starting the natural voice player")
        }
    }

    func end() {
        stopSpeaking()
        player.stop()
        if engine.isRunning { engine.stop() }
        playerReady = false
        system.end()
    }

    // MARK: Speaking

    func speak(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if isListening { finishListening() }

        if !useSystemVoice {
            isSpeaking = true
            defer { isSpeaking = false }
            if let audio = await fetchAudio(for: text),
               let buffer = Self.pcmBuffer(from: audio.data, sampleRate: audio.sampleRate),
               prepare(for: buffer.format) {
                failures = 0
                await play(buffer)
                return
            }
            failures += 1
        }
        // The natural voice didn't work for this line, so the iPhone voice reads it.
        await system.speak(text)
    }

    /// Asks the text-to-speech model to read the line. Returns nil on any failure.
    private func fetchAudio(for text: String) async -> SpokenAudio? {
        let model = model
        let task = Task { () -> SpokenAudio? in
            do {
                let response = try await model.generateContent(text)
                let parts = response.candidates.first?.content.parts ?? []
                guard let audio = parts.compactMap({ $0 as? InlineDataPart })
                    .first(where: { $0.mimeType.hasPrefix("audio/") }) else { return nil }
                return SpokenAudio(data: audio.data, sampleRate: Self.sampleRate(from: audio.mimeType))
            } catch {
                print("😡 ERROR: \(error) getting natural voice audio")
                return nil
            }
        }
        requestTask = task
        defer { requestTask = nil }
        let audio = await task.value
        return Task.isCancelled ? nil : audio
    }

    /// Rewires the player if this line uses a different sample rate. False if that fails.
    private func prepare(for format: AVAudioFormat) -> Bool {
        guard format.sampleRate != playerSampleRate else { return true }
        do {
            try engine.connectNode(player, to: engine.mainMixerNode, format: format)
            try player.playAudio()
            playerSampleRate = format.sampleRate
            return true
        } catch {
            print("😡 ERROR: \(error.localizedDescription) rewiring the natural voice player")
            return false
        }
    }

    private func play(_ buffer: AVAudioPCMBuffer) async {
        await withCheckedContinuation { continuation in
            playContinuation = continuation
            Self.schedule(buffer, on: player, io: self)
        }
    }

    private func finishedPlaying() {
        playContinuation?.resume()
        playContinuation = nil
    }

    func stopSpeaking() {
        requestTask?.cancel()
        player.stop()
        try? player.playAudio()
        finishedPlaying()
        system.stopSpeaking()
    }

    // MARK: Listening (Apple's recognizer)

    func listen(hints: [String], endsOnSilence: Bool) async throws -> String {
        if isSpeaking { stopSpeaking() }
        return try await system.listen(hints: hints, endsOnSilence: endsOnSilence)
    }

    func finishListening() {
        system.finishListening()
    }

    // MARK: Audio helpers (these run off the main actor)

    /// Reads the rate from a mime type like "audio/L16;codec=pcm;rate=24000".
    nonisolated private static func sampleRate(from mimeType: String) -> Double {
        mimeType.components(separatedBy: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.hasPrefix("rate=") }
            .flatMap { Double($0.dropFirst(5)) } ?? defaultSampleRate
    }

    /// Turns 16-bit PCM into the 32-bit float buffer the player wants.
    nonisolated private static func pcmBuffer(from data: Data, sampleRate: Double) -> AVAudioPCMBuffer? {
        let frames = data.count / MemoryLayout<Int16>.size
        guard frames > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        data.withUnsafeBytes { raw in
            for index in 0..<frames {
                let sample = raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self)
                channel[index] = Float(Int16(littleEndian: sample)) / 32_768
            }
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        return buffer
    }

    nonisolated private static func schedule(_ buffer: AVAudioPCMBuffer, on player: AVAudioPlayerNode, io: NaturalSpeechIO) {
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
            Task { @MainActor in io.finishedPlaying() }
        }
    }
}

#if DEBUG
extension NaturalSpeechIO {
    /// Debug check: has the voice read `text`, then has Gemini transcribe that audio
    /// back. If the two match, the voice read the line instead of answering it.
    static func roundTrip(_ text: String) async -> String {
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let voice = ai.generativeModel(
            modelName: modelName,
            generationConfig: GenerationConfig(responseModalities: [.audio], speechConfig: SpeechConfig(voiceName: voiceName)),
            requestOptions: RequestOptions(timeout: 20))
        do {
            let start = Date.now
            let response = try await voice.generateContent(text)
            let seconds = Date.now.timeIntervalSince(start)
            guard let audio = (response.candidates.first?.content.parts ?? [])
                .compactMap({ $0 as? InlineDataPart }).first else { return "No audio came back." }
            let rate = sampleRate(from: audio.mimeType)
            let heard = try await ai.generativeModel(modelName: CardGenerator.modelName).generateContent(
                InlineDataPart(data: wavFile(pcm: audio.data, sampleRate: rate), mimeType: "audio/wav"),
                "Transcribe this audio exactly. Output only the words spoken.")
            let speech = Double(audio.data.count / 2) / rate
            return """
            Voice replied in \(seconds.formatted(.number.precision(.fractionLength(1)))) s \
            with \(speech.formatted(.number.precision(.fractionLength(1)))) s of speech.
            Sent: \(text)
            Heard: \(heard.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "(nothing)")
            """
        } catch {
            return "Error: \(error.localizedDescription)"
        }
    }

    /// Wraps raw 16-bit mono PCM in a WAV header so another model can listen to it.
    private static func wavFile(pcm: Data, sampleRate: Double) -> Data {
        var wav = Data()
        func append<T>(_ value: T) { withUnsafeBytes(of: value) { wav.append(contentsOf: $0) } }
        let rate = UInt32(sampleRate)
        wav.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + pcm.count).littleEndian)
        wav.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16).littleEndian)
        append(UInt16(1).littleEndian); append(UInt16(1).littleEndian)
        append(rate.littleEndian); append((rate * 2).littleEndian)
        append(UInt16(2).littleEndian); append(UInt16(16).littleEndian)
        wav.append(contentsOf: Array("data".utf8)); append(UInt32(pcm.count).littleEndian)
        wav.append(pcm)
        return wav
    }
}
#endif

import AVFoundation
import FirebaseAILogic
import Observation

/// Labs (experimental): the professor speaks with Gemini's natural live voice.
///
/// Only the speaking goes through the Gemini Live API. If the Live model also
/// heard the student, it would answer out loud by itself and talk over the
/// grader. So the app sends each line as text, the model reads it aloud word
/// for word, and listening stays with Apple's on-device recognizer.
///
/// Any problem (no network, slow start, closed connection) falls back to the
/// iPhone voice, so a cold call never stalls.
@Observable
final class LiveSpeechIO: SpeechIO {
    /// Preview model from the Firebase AI Logic models page (Gemini Developer API).
    /// Preview models can change, so this is the one place to update it.
    static let modelName = "gemini-3.1-flash-live-preview"
    static let voiceName = "Charon"
    /// If no audio has arrived by then, the iPhone voice reads the line instead.
    static let firstAudioDeadline: TimeInterval = 4

    /// Listening, the live transcript, the level meter and the fallback voice.
    @ObservationIgnored private let system = SystemSpeechIO()

    private(set) var isSpeaking = false
    var liveTranscript: String { system.liveTranscript }
    var level: Double { system.level }
    var isListening: Bool { system.isListening }

    @ObservationIgnored private var session: LiveSession?
    @ObservationIgnored private var connectTask: Task<LiveSession, Error>?
    @ObservationIgnored private var receiveTask: Task<Void, Never>?
    /// Set after any Live failure. From then on the iPhone voice speaks.
    @ObservationIgnored private var useSystemVoice = false

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)

    // State of the line being spoken.
    @ObservationIgnored private var speakContinuation: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var receivedAudio = false
    @ObservationIgnored private var serverTurnDone = false
    @ObservationIgnored private var buffersPlaying = 0
    /// After stopSpeaking, the rest of that turn's audio is thrown away.
    @ObservationIgnored private var discardingTurn = false

    // MARK: Session

    func requestPermissions() async -> Bool {
        await system.requestPermissions()
    }

    func begin() {
        system.begin()
        guard let format else {
            useSystemVoice = true
            return
        }
        engine.attach(player)
        do {
            try engine.connectNode(player, to: engine.mainMixerNode, format: format)
            try engine.start()
            try player.playAudio()
        } catch {
            print("😡 ERROR: \(error.localizedDescription) starting the natural voice player")
            useSystemVoice = true
            return
        }
        // Connect now, while the questions are being prepared, so the first one isn't delayed.
        _ = connect()
    }

    func end() {
        stopSpeaking()
        receiveTask?.cancel()
        receiveTask = nil
        connectTask?.cancel()
        connectTask = nil
        if let session {
            Task { await session.close() }
        }
        session = nil
        player.stop()
        if engine.isRunning { engine.stop() }
        system.end()
    }

    private func connect() -> Task<LiveSession, Error> {
        if let connectTask { return connectTask }
        let task = Task { () throws -> LiveSession in
            let model = FirebaseAI.firebaseAI(backend: .googleAI()).liveModel(
                modelName: Self.modelName,
                generationConfig: LiveGenerationConfig(
                    responseModalities: [.audio],
                    speech: SpeechConfig(voiceName: Self.voiceName)
                ),
                systemInstruction: ModelContent(parts: """
                You are the voice of a business school professor. Read aloud exactly the text \
                you are given, word for word, in a natural and engaging speaking voice. \
                Never answer it, add to it, or comment on it.
                """)
            )
            let session = try await model.connect()
            self.session = session
            self.receiveTask = Task { await self.receive(from: session) }
            return session
        }
        connectTask = task
        return task
    }

    // MARK: Speaking

    func speak(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if isListening { finishListening() }

        if !useSystemVoice, await speakWithLiveVoice(text) { return }
        // The live voice didn't work for this line, so the iPhone voice reads it.
        useSystemVoice = true
        await system.speak(text)
    }

    /// Returns false when the line has to be spoken by the iPhone voice instead.
    private func speakWithLiveVoice(_ text: String) async -> Bool {
        let session: LiveSession
        do {
            session = try await connect().value
        } catch {
            print("😡 ERROR: \(error) connecting to the Gemini live voice")
            return false
        }

        receivedAudio = false
        serverTurnDone = false
        buffersPlaying = 0
        discardingTurn = false
        isSpeaking = true
        defer { isSpeaking = false }

        let words = Double(text.split(separator: " ").count)
        let watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.firstAudioDeadline))
            guard let self, !Task.isCancelled else { return }
            if !self.receivedAudio {
                self.finishLine(success: false)
                return
            }
            // Safety net for a line that started but never finished.
            try? await Task.sleep(for: .seconds(words * 0.6 + 6))
            if !Task.isCancelled { self.finishLine(success: true) }
        }
        let spoke = await withCheckedContinuation { continuation in
            speakContinuation = continuation
            Task { await session.sendContent(text, turnComplete: true) }
        }
        watchdog.cancel()
        return spoke
    }

    func stopSpeaking() {
        player.stop()
        try? player.playAudio()
        discardingTurn = true
        buffersPlaying = 0
        system.stopSpeaking()
        finishLine(success: true)
    }

    private func finishLine(success: Bool) {
        if !success { discardingTurn = true }
        speakContinuation?.resume(returning: success)
        speakContinuation = nil
    }

    // MARK: Receiving audio

    private func receive(from session: LiveSession) async {
        do {
            for try await message in session.responses {
                guard case let .content(content) = message.payload else { continue }
                for part in content.modelTurn?.parts ?? [] {
                    if let audio = part as? InlineDataPart, audio.mimeType.hasPrefix("audio/pcm") {
                        play(audio.data)
                    }
                }
                if content.isTurnComplete || content.wasInterrupted {
                    serverTurnDone = true
                    if discardingTurn {
                        discardingTurn = false
                    } else {
                        finishIfDone()
                    }
                }
            }
        } catch {
            print("😡 ERROR: \(error) from the Gemini live voice")
        }
        // The connection closed. Anything still waiting falls back to the iPhone voice.
        self.session = nil
        useSystemVoice = true
        if speakContinuation != nil { finishLine(success: receivedAudio) }
    }

    private func play(_ data: Data) {
        guard !discardingTurn, speakContinuation != nil, let format,
              let buffer = Self.pcmBuffer(from: data, format: format) else { return }
        receivedAudio = true
        buffersPlaying += 1
        Self.schedule(buffer, on: player, io: self)
    }

    private func bufferFinished() {
        buffersPlaying = max(buffersPlaying - 1, 0)
        finishIfDone()
    }

    private func finishIfDone() {
        if serverTurnDone && buffersPlaying == 0 && speakContinuation != nil {
            finishLine(success: true)
        }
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

    /// The live voice sends 16-bit PCM at 24 kHz. The player wants 32-bit floats.
    nonisolated private static func pcmBuffer(from data: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = data.count / MemoryLayout<Int16>.size
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        data.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            for index in 0..<frames {
                channel[index] = Float(Int16(littleEndian: samples[index])) / 32_768
            }
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        return buffer
    }

    nonisolated private static func schedule(_ buffer: AVAudioPCMBuffer, on player: AVAudioPlayerNode, io: LiveSpeechIO) {
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
            Task { @MainActor in io.bufferFinished() }
        }
    }
}

import AVFoundation
import Observation
import Speech

enum SpeechIOError: LocalizedError {
    case unavailable
    case failed

    var errorDescription: String? {
        switch self {
        case .unavailable: "Speech recognition isn't available right now."
        case .failed: "Couldn't hear that."
        }
    }
}

/// The voice layer of Cold Call. The session only talks to this protocol, so a
/// different engine (for example a natural-voice one) can be swapped in later.
@MainActor
protocol SpeechIO: AnyObject {
    var liveTranscript: String { get }
    /// Microphone loudness from 0 to 1, for the level meter.
    var level: Double { get }
    var isListening: Bool { get }
    var isSpeaking: Bool { get }

    func requestPermissions() async -> Bool
    func begin()
    func end()
    func speak(_ text: String) async
    func stopSpeaking()
    /// Listens until finishListening(), a pause after a few words (when
    /// endsOnSilence is true), or the time cap. Returns what was heard.
    func listen(hints: [String], endsOnSilence: Bool) async throws -> String
    func finishListening()
    /// Gets upcoming lines ready ahead of time, like the next question. Optional.
    func prepare(_ lines: [String])
}

extension SpeechIO {
    func prepare(_ lines: [String]) {}
}

/// Turn-based speech with Apple's built-in frameworks: AVSpeechSynthesizer
/// speaks, and SFSpeechRecognizer with AVAudioEngine listens.
@Observable
final class SystemSpeechIO: NSObject, SpeechIO {
    static let silenceToFinish: TimeInterval = 2
    static let minimumWordsBeforeSilence = 3
    static let maximumListen: TimeInterval = 45

    private(set) var liveTranscript = ""
    private(set) var level: Double = 0
    private(set) var isListening = false
    private(set) var isSpeaking = false

    // One synthesizer for the whole session. A synthesizer that gets freed stops mid-sentence.
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let voice = SystemSpeechIO.bestVoice()
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var lastHeard = Date()
    @ObservationIgnored private var listenContinuation: CheckedContinuation<String, Error>?
    @ObservationIgnored private var speakContinuation: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var previousSession: (category: AVAudioSession.Category, mode: AVAudioSession.Mode, options: AVAudioSession.CategoryOptions)?

    /// The voice in use, like "Ava (Premium)". Siri voices are never offered to apps.
    var voiceDescription: String {
        guard let voice else { return "System default" }
        let quality = switch voice.quality {
        case .premium: "Premium"
        case .enhanced: "Enhanced"
        default: "Default"
        }
        return "\(voice.name) (\(quality))"
    }

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: Permissions and audio session

    func requestPermissions() async -> Bool {
        #if targetEnvironment(simulator)
        // Starting the microphone deadlocks the Simulator's audio system and crashes
        // the app, so in the Simulator answers are typed. Speaking still works.
        print("😡 ERROR: The microphone is turned off in the Simulator, so Cold Call answers are typed")
        return false
        #else
        guard await Self.requestSpeechAuthorization() == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
        #endif
    }

    /// Switches to an audio session that can both play and record, remembering the old one.
    func begin() {
        let session = AVAudioSession.sharedInstance()
        previousSession = (session.category, session.mode, session.categoryOptions)
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .duckOthers])
            try session.setActive(true)
        } catch {
            print("😡 ERROR: \(error.localizedDescription) starting the Cold Call audio session")
        }
    }

    /// Stops everything and puts the previous audio session back.
    func end() {
        stopListening()
        stopSpeaking()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
            if let previousSession {
                try session.setCategory(previousSession.category, mode: previousSession.mode, options: previousSession.options)
            }
        } catch {
            print("😡 ERROR: \(error.localizedDescription) restoring the audio session")
        }
        previousSession = nil
    }

    // MARK: Speaking

    func speak(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // Never listen while speaking, so the app doesn't transcribe itself.
        if isListening { finishListening() }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        isSpeaking = true
        // Safety net: if the synthesizer never reports back, carry on anyway.
        let limit = Double(text.split(separator: " ").count) * 0.6 + 5
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(limit))
            if !Task.isCancelled { self?.finishedSpeaking() }
        }
        await withCheckedContinuation { continuation in
            speakContinuation?.resume()
            speakContinuation = continuation
            synthesizer.speak(utterance)
        }
        timeout.cancel()
        isSpeaking = false
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
        finishedSpeaking()
    }

    private func finishedSpeaking() {
        speakContinuation?.resume()
        speakContinuation = nil
    }

    // MARK: Listening

    func listen(hints: [String], endsOnSilence: Bool) async throws -> String {
        guard let recognizer, recognizer.isAvailable else { throw SpeechIOError.unavailable }
        if synthesizer.isSpeaking { stopSpeaking() }
        stopListening()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        // Jargon from the card, like "duration" or "convexity", is recognized more reliably.
        request.contextualStrings = hints

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw SpeechIOError.unavailable }
        Self.installTap(on: input, format: format, request: request, io: self)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            print("😡 ERROR: \(error.localizedDescription) starting the microphone")
            throw SpeechIOError.failed
        }

        self.request = request
        liveTranscript = ""
        level = 0
        lastHeard = .now
        isListening = true
        let started = Date.now

        return try await withCheckedThrowingContinuation { continuation in
            listenContinuation = continuation
            task = Self.startRecognition(recognizer: recognizer, request: request, io: self)
            // Checks four times a second whether the answer is over.
            watchdog = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard let self, self.isListening else { return }
                    let words = self.liveTranscript.split(separator: " ").count
                    let quiet = Date.now.timeIntervalSince(self.lastHeard)
                    let pausedAfterAnswer = endsOnSilence
                        && words >= Self.minimumWordsBeforeSilence
                        && quiet >= Self.silenceToFinish
                    if pausedAfterAnswer || Date.now.timeIntervalSince(started) >= Self.maximumListen {
                        self.finishListening()
                    }
                }
            }
        }
    }

    /// Ends the answer now ("I'm done", or letting go of Hold to talk) and returns what was heard.
    func finishListening() {
        guard isListening else { return }
        let transcript = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        stopListening()
        listenContinuation?.resume(returning: transcript)
        listenContinuation = nil
    }

    private func failListening() {
        stopListening()
        listenContinuation?.resume(throwing: SpeechIOError.failed)
        listenContinuation = nil
    }

    private func stopListening() {
        watchdog?.cancel()
        watchdog = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        isListening = false
        level = 0
    }

    private func recognitionUpdate(text: String?, isFinal: Bool, failed: Bool) {
        guard isListening else { return }
        if let text, text != liveTranscript {
            liveTranscript = text
            lastHeard = .now
        }
        if isFinal {
            finishListening()
        } else if failed {
            // Keep what was already heard. Only an error with no words at all counts as a failure.
            if liveTranscript.isEmpty { failListening() } else { finishListening() }
        }
    }

    private func updateLevel(_ newLevel: Double) {
        guard isListening else { return }
        level = level * 0.6 + newLevel * 0.4
    }

    // MARK: Audio thread helpers
    // These run off the main actor. Each one hops back to the main actor before touching state.

    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    nonisolated private static func installTap(on input: AVAudioInputNode, format: AVAudioFormat,
                                               request: SFSpeechAudioBufferRecognitionRequest, io: SystemSpeechIO) {
        // Deprecated in iOS 27, but its throwing replacement isn't exposed to Swift yet in this SDK.
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            let level = rmsLevel(of: buffer)
            Task { @MainActor in io.updateLevel(level) }
        }
    }

    nonisolated private static func startRecognition(recognizer: SFSpeechRecognizer,
                                                     request: SFSpeechAudioBufferRecognitionRequest,
                                                     io: SystemSpeechIO) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in io.recognitionUpdate(text: text, isFinal: isFinal, failed: failed) }
        }
    }

    /// Loudness of one audio buffer from 0 (silence, -50 dB or quieter) to 1 (0 dB).
    nonisolated static func rmsLevel(of buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count {
            sum += samples[index] * samples[index]
        }
        let rms = (sum / Float(count)).squareRoot()
        let decibels = 20 * log10(max(rms, 0.000_001))
        return Double(min(max((decibels + 50) / 50, 0), 1))
    }

    /// The best installed en-US voice: Premium, then Enhanced, then the default one.
    nonisolated static func bestVoice() -> AVSpeechSynthesisVoice? {
        let best = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en-US" && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .max { $0.quality.rawValue < $1.quality.rawValue }
        if let best, best.quality != .default { return best }
        return AVSpeechSynthesisVoice(language: "en-US")
    }
}

extension SystemSpeechIO: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finishedSpeaking() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finishedSpeaking() }
    }
}

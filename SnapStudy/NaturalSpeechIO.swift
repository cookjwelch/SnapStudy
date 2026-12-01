import AVFoundation
import FirebaseAILogic
import Observation
import Synchronization

/// Labs (experimental): the professor speaks with a natural Gemini voice.
///
/// Each line is sent to a Gemini text-to-speech model, which reads it word for
/// word. (A Live conversation model was tried first, but when handed a question
/// it answered it instead of reading it.) Listening stays with Apple's on-device
/// recognizer, so the transcript, silence detection and Hold to talk work the
/// same as with the iPhone voice.
///
/// To keep the wait short:
/// - the next question is fetched ahead of time, as a whole clip, while the student answers;
/// - other lines (feedback, follow-ups) are streamed, so they start as soon as audio arrives.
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
    /// Silence played after every line, so the speaker finishes cleanly before
    /// the player pauses or the microphone starts.
    static let trailingSilence = 0.12
    /// How much of a streamed line is held back until the stream ends, so its ending
    /// can still be trimmed and faded.
    static let streamHoldBack = 0.6
    /// After this many failed lines in a row, the iPhone voice takes over for good.
    static let failuresBeforeGivingUp = 2

    /// Listening, the live transcript, the level meter and the fallback voice.
    @ObservationIgnored private let system = SystemSpeechIO()

    private(set) var isSpeaking = false
    var liveTranscript: String { system.liveTranscript }
    var level: Double { system.level }
    var isListening: Bool { system.isListening }

    @ObservationIgnored private let model = AIClient.shared.generativeModel(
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
    /// The sample rate the player is wired for. It is rewired if a reply uses another one.
    @ObservationIgnored private var playerSampleRate = NaturalSpeechIO.defaultSampleRate
    @ObservationIgnored private var failures = 0
    /// Set by stopSpeaking, so a stopped line isn't read again by the iPhone voice.
    @ObservationIgnored private var stopRequested = false

    /// Lines fetched ahead of time, by their text.
    @ObservationIgnored private var prefetched: [String: Task<SpokenAudio?, Never>] = [:]
    /// The line being streamed or fetched, so it can be cancelled.
    @ObservationIgnored private var streamTask: Task<Bool, Never>?
    @ObservationIgnored private var fetchTask: Task<SpokenAudio?, Never>?
    // Playback of the current line.
    @ObservationIgnored private var buffersPlaying = 0
    @ObservationIgnored private var allScheduled = false
    @ObservationIgnored private var playContinuation: CheckedContinuation<Void, Never>?

    /// One whole line of speech from the model.
    private struct SpokenAudio: Sendable {
        let data: Data
        let sampleRate: Double
    }

    /// When the voice model last said its rate limit was reached, shared by every session.
    /// Set from background fetches too, so it is guarded by a lock.
    nonisolated private static let quotaHitAt = Mutex<Date?>(nil)

    /// Records a quota error, so the iPhone voice reads the next lines right away
    /// instead of trying the natural voice (twice) for every line.
    nonisolated private static func noteError(_ error: Error) {
        guard SpeechAudio.isQuotaExceeded(String(describing: error)) else { return }
        print("😡 ERROR: the natural voice reached its rate limit, using the iPhone voice for a minute")
        quotaHitAt.withLock { $0 = .now }
    }

    private var useSystemVoice: Bool {
        !playerReady || failures >= Self.failuresBeforeGivingUp
            || SpeechAudio.stillOverQuota(since: Self.quotaHitAt.withLock { $0 })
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
            engine.prepare()
            playerReady = true
        } catch {
            print("😡 ERROR: \(error.localizedDescription) setting up the natural voice player")
        }
    }

    func end() {
        stopSpeaking()
        prefetched.values.forEach { $0.cancel() }
        prefetched = [:]
        player.stop()
        if engine.isRunning { engine.stop() }
        playerReady = false
        system.end()
    }

    /// Fetches upcoming lines (like the next question) in the background.
    func prepare(_ lines: [String]) {
        guard !useSystemVoice else { return }
        for line in lines.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        where !line.isEmpty && prefetched[line] == nil {
            let model = model
            prefetched[line] = Task { await Self.fetchWhole(line, with: model) }
        }
    }

    // MARK: Speaking

    func speak(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if isListening { finishListening() }
        stopRequested = false

        if !useSystemVoice {
            isSpeaking = true
            defer { isSpeaking = false }
            if await speakNaturally(text) {
                failures = 0
                return
            }
            if stopRequested { return }
            failures += 1
        }
        // The natural voice didn't work for this line, so the iPhone voice reads it.
        await system.speak(text)
    }

    /// Plays a prefetched line if there is one, otherwise streams it. False on failure.
    private func speakNaturally(_ text: String) async -> Bool {
        guard startPlayer() else { return false }
        defer { engine.pause() }   // A paused player can't crackle between lines.

        if let pending = prefetched.removeValue(forKey: text), let audio = await pending.value {
            return stopRequested ? true : await playWhole(audio)
        }
        // Lines that weren't prefetched (feedback and follow-ups) are streamed, so they
        // start as soon as the first audio arrives.
        if await stream(text) { return true }
        // Streaming didn't work, so try one whole-line request, unless the rate limit
        // was the reason (another request would only fail too).
        guard !stopRequested else { return true }
        guard !useSystemVoice else { return false }
        let model = model
        let fetch = Task { await Self.fetchWhole(text, with: model) }
        fetchTask = fetch
        defer { fetchTask = nil }
        guard let audio = await fetch.value, !stopRequested else { return stopRequested }
        return await playWhole(audio)
    }

    private func playWhole(_ audio: SpokenAudio) async -> Bool {
        guard rewire(for: audio.sampleRate) else { return false }
        let samples = SpeechAudio.cleaned(SpeechAudio.samples(fromPCM16: audio.data), sampleRate: audio.sampleRate,
                                          isStart: true, isEnd: true)
        await playAll {
            schedule(samples, sampleRate: audio.sampleRate)
            scheduleSilence(sampleRate: audio.sampleRate)
        }
        return true
    }

    /// Streams one line. The newest 0.6 s is always held back, so when the stream
    /// ends the whole ending  can still be trimmed and faded.
    private func stream(_ text: String) async -> Bool {
        buffersPlaying = 0
        allScheduled = false
        let task = Task { () -> Bool in
            var assembler: StreamAssembler?
            do {
                for try await response in try model.generateContentStream(text) {
                    for part in response.candidates.first?.content.parts ?? [] {
                        guard let audio = part as? InlineDataPart, audio.mimeType.hasPrefix("audio/") else { continue }
                        if assembler == nil {
                            let rate = Self.sampleRate(from: audio.mimeType)
                            guard rewire(for: rate) else { return false }
                            assembler = StreamAssembler(sampleRate: rate, holdBackSeconds: Self.streamHoldBack)
                        }
                        if stopRequested { return true }
                        if let ready = assembler?.add(SpeechAudio.samples(fromPCM16: audio.data)), let rate = assembler?.sampleRate {
                            schedule(ready, sampleRate: rate)
                        }
                    }
                }
            } catch {
                print("😡 ERROR: \(error) streaming natural voice audio")
                Self.noteError(error)
                // Keep whatever already played. With no audio at all, the iPhone voice takes over.
                if assembler == nil { return false }
            }
            guard var assembler else { return false }
            // After a stop, the held-back tail must not play at the start of the next line.
            if stopRequested || Task.isCancelled { return true }
            schedule(assembler.finish(), sampleRate: assembler.sampleRate)
            scheduleSilence(sampleRate: assembler.sampleRate)
            return true
        }
        streamTask = task
        defer { streamTask = nil }
        let spoke = await task.value
        guard spoke, !Task.isCancelled else { return spoke }
        await waitForPlayback()
        return true
    }

    private func startPlayer() -> Bool {
        do {
            if !engine.isRunning { try engine.start() }
            if !player.isPlaying { try player.playAudio() }
            return true
        } catch {
            print("😡 ERROR: \(error.localizedDescription) starting the natural voice player")
            return false
        }
    }

    /// Rewires the player if a line uses a different sample rate. False if that fails.
    private func rewire(for sampleRate: Double) -> Bool {
        guard sampleRate != playerSampleRate else { return true }
        do {
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
            try engine.connectNode(player, to: engine.mainMixerNode, format: format)
            try player.playAudio()
            playerSampleRate = sampleRate
            return true
        } catch {
            print("😡 ERROR: \(error.localizedDescription) rewiring the natural voice player")
            return false
        }
    }

    // MARK: Playback bookkeeping

    private func schedule(_ samples: [Float], sampleRate: Double) {
        guard let buffer = Self.pcmBuffer(from: samples, sampleRate: sampleRate) else { return }
        buffersPlaying += 1
        Self.schedule(buffer, on: player, io: self)
    }

    private func scheduleSilence(sampleRate: Double) {
        schedule([Float](repeating: 0, count: Int(sampleRate * Self.trailingSilence)), sampleRate: sampleRate)
    }

    /// Schedules everything, then waits until it has all played.
    private func playAll(_ scheduleBuffers: () -> Void) async {
        buffersPlaying = 0
        allScheduled = false
        scheduleBuffers()
        await waitForPlayback()
    }

    private func waitForPlayback() async {
        allScheduled = true
        guard buffersPlaying > 0 else { return }
        await withCheckedContinuation { playContinuation = $0 }
    }

    private func bufferFinished() {
        buffersPlaying = max(buffersPlaying - 1, 0)
        if allScheduled && buffersPlaying == 0 { resumePlayback() }
    }

    private func resumePlayback() {
        playContinuation?.resume()
        playContinuation = nil
    }

    func stopSpeaking() {
        stopRequested = true
        streamTask?.cancel()
        fetchTask?.cancel()
        player.stop()
        buffersPlaying = 0
        resumePlayback()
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

    /// Fetches a whole line in one request, for prefetching.
    nonisolated private static func fetchWhole(_ text: String, with model: GenerativeModel) async -> SpokenAudio? {
        do {
            let response = try await model.generateContent(text)
            let parts = response.candidates.first?.content.parts ?? []
            guard let audio = parts.compactMap({ $0 as? InlineDataPart })
                .first(where: { $0.mimeType.hasPrefix("audio/") }) else { return nil }
            return SpokenAudio(data: audio.data, sampleRate: sampleRate(from: audio.mimeType))
        } catch {
            print("😡 ERROR: \(error) prefetching natural voice audio")
            noteError(error)
            return nil
        }
    }

    /// Reads the rate from a mime type like "audio/L16;codec=pcm;rate=24000".
    nonisolated private static func sampleRate(from mimeType: String) -> Double {
        mimeType.components(separatedBy: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.hasPrefix("rate=") }
            .flatMap { Double($0.dropFirst(5)) } ?? defaultSampleRate
    }

    nonisolated private static func pcmBuffer(from samples: [Float], sampleRate: Double) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        samples.withUnsafeBufferPointer { source in
            channel.update(from: source.baseAddress!, count: samples.count)
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        return buffer
    }

    nonisolated private static func schedule(_ buffer: AVAudioPCMBuffer, on player: AVAudioPlayerNode, io: NaturalSpeechIO) {
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
            Task { @MainActor in io.bufferFinished() }
        }
    }
}

#if DEBUG
extension NaturalSpeechIO {
    /// Debug check: has the voice read `text` (streamed), then has Gemini transcribe
    /// that audio back. Also reports how fast audio starts and how loud the last
    /// moments of the clip are, to track down noise at the end of lines.
    static func roundTrip(_ text: String) async -> String {
        let ai = AIClient.shared
        let voice = ai.generativeModel(
            modelName: modelName,
            generationConfig: GenerationConfig(responseModalities: [.audio], speechConfig: SpeechConfig(voiceName: voiceName)),
            requestOptions: RequestOptions(timeout: 20))
        do {
            let start = Date.now
            var firstAudio: TimeInterval?
            var chunks = 0
            var pcm = Data()
            var mimeType = ""
            for try await response in try voice.generateContentStream(text) {
                for part in response.candidates.first?.content.parts ?? [] {
                    guard let audio = part as? InlineDataPart, audio.mimeType.hasPrefix("audio/") else { continue }
                    if firstAudio == nil { firstAudio = Date.now.timeIntervalSince(start) }
                    chunks += 1
                    mimeType = audio.mimeType
                    pcm.append(audio.data)
                }
            }
            let total = Date.now.timeIntervalSince(start)
            guard !pcm.isEmpty else { return "No audio came back." }
            let rate = sampleRate(from: mimeType)
            let heard = try await ai.generativeModel(modelName: CardGenerator.modelName).generateContent(
                InlineDataPart(data: wavFile(pcm: pcm, sampleRate: rate), mimeType: "audio/wav"),
                "Transcribe this audio exactly. Output only the words spoken.")
            let speech = Double(pcm.count / 2) / rate
            let samples = SpeechAudio.samples(fromPCM16: pcm)
            let kept = SpeechAudio.endOfSpeech(in: samples, sampleRate: rate) ?? samples.count
            let trimmed = Double(samples.count - kept) / rate
            let one = { (value: Double) in value.formatted(.number.precision(.fractionLength(1))) }
            return """
            First audio after \(one(firstAudio ?? total)) s, all \(chunks) chunks after \(one(total)) s, \(one(speech)) s of speech.
            Format: \(mimeType), \(pcm.count) bytes.
            Loudness of the last 0.5 s (dB, 50 ms steps): \(tailProfile(pcm, sampleRate: rate))
            Cleanup trims the last \(trimmed.formatted(.number.precision(.fractionLength(2)))) s. After cleanup: \(tailProfile(Data(pcm.prefix(kept * 2)), sampleRate: rate))
            Sent: \(text)
            Heard: \(heard.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "(nothing)")
            """
        } catch {
            return "Error: \(error.localizedDescription)"
        }
    }

    /// Loudness of each 50 ms window in the last half second, plus the first bytes.
    private static func tailProfile(_ pcm: Data, sampleRate: Double) -> String {
        let samples = pcm.count / 2
        let window = Int(sampleRate * 0.05)
        var levels: [String] = []
        for step in stride(from: 10, through: 1, by: -1) {
            let end = samples - (step - 1) * window
            let begin = max(end - window, 0)
            guard begin < end else { continue }
            var sum = 0.0
            pcm.withUnsafeBytes { raw in
                for index in begin..<end {
                    let value = Double(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self))) / 32_768
                    sum += value * value
                }
            }
            let rms = (sum / Double(end - begin)).squareRoot()
            levels.append(String(Int((20 * log10(max(rms, 0.000_01))).rounded())))
        }
        let head = pcm.prefix(8).map { String(format: "%02x", $0) }.joined(separator: " ")
        return levels.joined(separator: ", ") + ". First bytes: " + head
    }

    /// Debug check: fetches teacher responses and questions exactly the way the app
    /// does, then reports loudness (dB, 50 ms steps) of the first and last 0.6 s of
    /// each clip, raw and as it plays after cleanup. Static shows up as a bump in a
    /// quiet stretch before the first word or after the last one.
    static func edgeCheck() async -> String {
        let lines = [
            "Spot on. You nailed the key idea.",
            "Not quite. The key idea is that a dollar today is worth more than a dollar tomorrow.",
            "No problem. The answer is: current assets minus current liabilities.",
            "Walk me through it: what is net present value, and why do we discount future cash flows?",
            "What does WACC stand for, and what does it represent?",
            "How would you define customer acquisition cost?",
        ]
        let voice = AIClient.shared.generativeModel(
            modelName: modelName,
            generationConfig: GenerationConfig(responseModalities: [.audio], speechConfig: SpeechConfig(voiceName: voiceName)),
            requestOptions: RequestOptions(timeout: 20))
        var report: [String] = []
        for (number, line) in lines.enumerated() {
            guard let audio = await fetchWhole(line, with: voice) else {
                report.append("\(number + 1). No audio came back.")
                continue
            }
            let raw = SpeechAudio.samples(fromPCM16: audio.data)
            let played = SpeechAudio.cleaned(raw, sampleRate: audio.sampleRate, isStart: true, isEnd: true)
            let rate = audio.sampleRate
            let burstCut = Double(raw.count - SpeechAudio.withoutTrailingBurst(raw, sampleRate: rate).count) / rate
            report.append("""
            \(number + 1). \(number < 3 ? "Response" : "Question"), \(String(format: "%.1f", Double(raw.count) / rate)) s, burst cut \(String(format: "%.2f", burstCut)) s
            raw start: \(levels(raw, fromStart: true, sampleRate: rate))
            raw end: \(levels(raw, fromStart: false, sampleRate: rate))
            played end: \(levels(played, fromStart: false, sampleRate: rate))
            """)
        }
        return report.joined(separator: "\n")
    }

    /// Debug check: streams three teacher responses exactly the way Cold Call plays
    /// feedback (pieces through StreamAssembler, then its cleaned ending), and reports
    /// how each one ends, raw and as played. Static shows up as a loud slice after a
    /// quiet one near the end of "played end". Uses 3 voice requests.
    static func streamEdgeCheck() async -> String {
        let lines = [
            "Spot on. You nailed the key idea.",
            "Not quite. The key idea is that a dollar today is worth more than a dollar tomorrow.",
            "No problem. The answer is: current assets minus current liabilities.",
        ]
        let voice = AIClient.shared.generativeModel(
            modelName: modelName,
            generationConfig: GenerationConfig(responseModalities: [.audio], speechConfig: SpeechConfig(voiceName: voiceName)),
            requestOptions: RequestOptions(timeout: 20))
        var report: [String] = []
        for (number, line) in lines.enumerated() {
            var raw: [Float] = []
            var played: [Float] = []
            var assembler: StreamAssembler?
            var chunkSizes: [Int] = []
            do {
                for try await response in try voice.generateContentStream(line) {
                    for part in response.candidates.first?.content.parts ?? [] {
                        guard let audio = part as? InlineDataPart, audio.mimeType.hasPrefix("audio/") else { continue }
                        if assembler == nil {
                            assembler = StreamAssembler(sampleRate: sampleRate(from: audio.mimeType), holdBackSeconds: streamHoldBack)
                        }
                        let samples = SpeechAudio.samples(fromPCM16: audio.data)
                        chunkSizes.append(samples.count)
                        raw += samples
                        if let ready = assembler?.add(samples) { played += ready }
                    }
                }
            } catch {
                report.append("\(number + 1). Error: \(error.localizedDescription)")
                continue
            }
            guard var assembler else {
                report.append("\(number + 1). No audio came back.")
                continue
            }
            played += assembler.finish()
            let rate = assembler.sampleRate
            let tail = Array(played.suffix(Int(rate * 0.6)))
            report.append("""
            \(number + 1). Streamed response, \(chunkSizes.count) pieces, last piece \(String(format: "%.2f", Double(chunkSizes.last ?? 0) / rate)) s
            raw end: \(levels(raw, fromStart: false, sampleRate: rate))
            played end: \(levels(played, fromStart: false, sampleRate: rate))
            static suspected: \(hasBumpAfterQuiet(tail, sampleRate: rate) ? "YES" : "no")
            """)
        }
        return report.joined(separator: "\n")
    }

    /// True if a slice louder than -30 dB comes after a slice quieter than -45 dB:
    /// the speech had ended, then a sound came back. That is what static sounds like.
    private static func hasBumpAfterQuiet(_ samples: [Float], sampleRate: Double) -> Bool {
        let window = max(Int(sampleRate * 0.02), 1)
        var sawQuiet = false
        for start in stride(from: 0, to: samples.count, by: window) {
            let piece = samples[start..<min(start + window, samples.count)]
            let rms = (piece.reduce(0) { $0 + $1 * $1 } / Float(piece.count)).squareRoot()
            let decibels = 20 * log10(max(rms, 0.000_01))
            if decibels < -45 { sawQuiet = true } else if sawQuiet && decibels > -30 { return true }
        }
        return false
    }

    /// Loudness of twelve 50 ms slices at the start or the end of a clip.
    private static func levels(_ samples: [Float], fromStart: Bool, sampleRate: Double) -> String {
        let window = Int(sampleRate * 0.05)
        let span = min(samples.count, window * 12)
        let slice = fromStart ? Array(samples.prefix(span)) : Array(samples.suffix(span))
        return stride(from: 0, to: slice.count, by: window).map { start -> String in
            let piece = slice[start..<min(start + window, slice.count)]
            let rms = (piece.reduce(0) { $0 + $1 * $1 } / Float(piece.count)).squareRoot()
            return String(Int((20 * log10(max(rms, 0.000_01))).rounded()))
        }.joined(separator: " ")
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

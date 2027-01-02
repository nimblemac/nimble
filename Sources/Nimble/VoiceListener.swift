import AVFoundation
import NimbleCore
import Speech

/// Listens with Apple's on-device speech system. Audio never leaves the Mac, and it
/// works with Siri and Dictation turned off.
@MainActor
final class VoiceListener {
    var onText: ((String) -> Void)?
    var onSpeechStart: (() -> Void)?
    var onSpeechEnd: ((String) -> Void)?
    var onLevel: ((Double) -> Void)?
    var onProblem: ((String) -> Void)?
    /// Music, a video or a call is coming out of the speakers.
    var onPlaying: ((Bool) -> Void)?
    private(set) var isMacPlaying = false
    /// Other ways to read what was said last.
    private(set) var guesses: [String] = []

    private var engine: AVAudioEngine?
    private var soundCheck: Task<Void, Never>?
    private var feed: AudioFeed?
    private var playedSound: PlayedSound?
    private var filter: EchoFilter?
    private var current: Utterance?
    private var hints: [String] = []
    private var run = 0
    private static let tapFrames: AVAudioFrameCount = 1024
    /// Wireless headsets need about a second before the first sound arrives.
    private static let silenceLimit: Duration = .milliseconds(1500)
    private static let maxReopenings = 3

    static func requestAccess() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    func start(hints: [String]) async throws {
        try await startRecognizer(hints: hints)
        ignoreOwnSound()
        try openMicrophone()
        checkSound()
    }

    /// Music, videos and calls on this Mac are not for Nimble.
    private func ignoreOwnSound() {
        playedSound?.stop()
        playedSound = nil
        filter = nil
        guard Preferences.shared.ignoresOwnSound, let feed else { return }
        let source = run
        let filter = EchoFilter(onPlaying: { [weak self] isPlaying in
            Task { @MainActor in
                guard let self, source == self.run else { return }
                self.isMacPlaying = isPlaying
                self.onPlaying?(isPlaying)
            }
        }, toFeed: { feed.append($0) })
        let sound = PlayedSound(onNewSpeakers: { filter.startOver() }, onSound: { filter.add(played: $0, at: $1) })
        self.filter = filter
        playedSound = sound
        sound.start()
    }

    /// Always a new engine: an old one remembers the last microphone's format and goes silently deaf when it changes.
    private func openMicrophone() throws {
        closeMicrophone()
        guard let feed else { return }
        let engine = AVAudioEngine(), node = engine.inputNode
        self.engine = engine
        Microphone.use(Preferences.shared.microphone, on: node)
        let format = node.inputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw ActionError(message: "No microphone found.") }
        node.installTap(onBus: 0, bufferSize: Self.tapFrames, format: format, block: Self.tap(feed, filter))
        engine.prepare()
        try engine.start()
    }

    private func closeMicrophone() {
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
    }

    /// Even a quiet room sends sound. If none arrives, the microphone was unplugged or switched, so open it again.
    private func checkSound() {
        let source = run
        soundCheck?.cancel()
        soundCheck = Task { [weak self] in
            var last = 0, reopenings = 0
            while true {
                try? await Task.sleep(for: Self.silenceLimit)
                guard !Task.isCancelled, let self, source == run, let feed else { return }
                let count = feed.buffersHeard
                if count != last { last = count; reopenings = 0; continue }
                guard reopenings < Self.maxReopenings else {
                    onProblem?("I can't hear your microphone. Pick another under Voice and shortcuts.")
                    return
                }
                reopenings += 1
                do { try openMicrophone() } catch { NSLog("Nimble: opening the microphone again failed: %@", error.localizedDescription) }
            }
        }
    }

    #if NIMBLE_TOOLS
    /// Imitates a microphone that stops sending sound.
    func breakMicrophone() { engine?.inputNode.removeTap(onBus: 0) }
    var buffersHeard: Int { feed?.buffersHeard ?? 0 }
    #endif

    /// Separate from the microphone so recordings can be tested the same way.
    func startRecognizer(hints: [String]) async throws {
        self.hints = hints
        run += 1
        let first = try await Utterance.prepare(hints: hints)
        feed = AudioFeed(target: first.format) { [weak self] level, event in
            Task { @MainActor in self?.hear(level, event) }
        }
        use(first)
    }

    /// Hears the whole request again in one piece. Much more accurate than joining parts split at pauses.
    func hearAgain() async -> String? {
        guard let buffers = feed?.wholeSentence(), !buffers.isEmpty,
              let careful = try? await Utterance.prepare(hints: [], isAccurate: true) else { return nil }
        buffers.forEach { careful.input.yield(.init(buffer: $0)) }
        let text = try? await careful.finish()
        return text?.isEmpty == false ? text : nil
    }

    /// A long video has no pauses, so it would be one endless sentence.
    func cutSentence() {
        guard current != nil, feed?.cut() == true else { return }
        hear(0, .ended)
    }

    func startNewSentence() { feed?.startNewSentence() }

    func append(_ buffer: AVAudioPCMBuffer) { feed?.append(buffer) }

    func stop() {
        run += 1
        soundCheck?.cancel()
        closeMicrophone()
        playedSound?.stop()
        playedSound = nil
        filter = nil
        isMacPlaying = false
        feed = nil
        let last = current
        current = nil
        Task { await last?.cancel() }
    }

    private func use(_ next: Utterance) {
        next.onText = { [weak self] in self?.onText?($0) }
        current = next
        feed?.send(to: next.input)
    }

    private func hear(_ level: Double, _ event: SpeechGate.Event) {
        onLevel?(level)
        if event == .started { onSpeechStart?() }
        guard event == .ended, let done = current else { return }
        current = nil
        let source = run
        Task {
            do {
                async let next = Utterance.prepare(hints: hints)
                let text = try await done.finish()
                if source == run { guesses = done.guesses; onSpeechEnd?(text) }
                let ready = try await next
                if source == run { use(ready) } else { await ready.cancel() }
            } catch { if source == run { onProblem?("I stopped hearing you: \(error.localizedDescription)") } }
        }
    }

    private nonisolated static func tap(_ feed: AudioFeed, _ filter: EchoFilter?) -> AVAudioNodeTapBlock {
        { buffer, time in
            #if NIMBLE_TOOLS
            PretendVoice.mix(into: buffer)
            #endif
            guard let filter else { return feed.append(buffer) }
            filter.add(heard: buffer, at: AVAudioTime.seconds(forHostTime: time.hostTime))
        }
    }
}

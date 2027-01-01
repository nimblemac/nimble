#if NIMBLE_TOOLS
import AVFoundation
import NimbleCore

/// Adds a recorded voice to the real microphone, as if someone in the room spoke.
enum PretendVoice {
    nonisolated(unsafe) private static var samples: [Float] = []
    nonisolated(unsafe) private static var next = 0

    static func load(_ url: URL, after delay: Double, loudness: Float) throws {
        let file = try AVAudioFile(forReading: url)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              let converter = AVAudioConverter(from: file.processingFormat, to: format) else { return }
        try file.read(into: buffer)
        guard let voice = converter.changed(buffer), let sound = voice.floatChannelData?[0] else { return }
        samples = [Float](repeating: 0, count: Int(delay * 48_000)) + (0..<Int(voice.frameLength)).map { sound[$0] * loudness }
    }

    static func mix(into buffer: AVAudioPCMBuffer) {
        guard next < samples.count, let sound = buffer.floatChannelData?[0] else { return }
        for index in 0..<min(Int(buffer.frameLength), samples.count - next) { sound[index] += samples[next + index] }
        next += Int(buffer.frameLength)
    }
}

/// Plays a recording through the real listener at talking speed and logs what would run.
@MainActor
enum VoiceDiagnostics {
    /// Listens with the real microphone for a while and logs what would run. Nothing does.
    static func listen(for time: Duration) async -> String {
        let clock = ContinuousClock(), listener = VoiceListener(), start = clock.now
        let parser = CommandParser(appNames: AppCatalog.scan().names)
        var log = ["ignoring own sound: \(Preferences.shared.ignoresOwnSound)"]
        let router = PhraseRouter(listener: listener)
        router.isInstant = parser.canRunImmediately
        router.patience = { parser.parse($0).patience }
        router.onPhrase = { log.append("RUN at \(clock.now - start): “\($0)” -> \(parser.parse($0))") }
        listener.onPlaying = { log.append("sound \($0 ? "on" : "off") at \(clock.now - start)") }
        var most = 0
        router.onHeard = { most = max(most, $0.split(separator: " ").count) }
        var ignored = 0, like = Set<String>()
        router.onOverheard = { text in
            let words = text.lowercased().split(separator: " ").map { $0.filter(\.isLetter) }
            ignored = max(ignored, words.count)
            like.formUnion(words.filter { $0.hasPrefix("ni") || $0.hasPrefix("nu") || $0.hasSuffix("mble") || ["calculator", "hotel", "volume"].contains($0) })
        }
        defer { withExtendedLifetime(router) {} }
        listener.onProblem = { log.append("PROBLEM \($0)") }
        do {
            try await listener.start(hints: [])
            log.append("listening after \(clock.now - start)")
            try await Task.sleep(for: time)
            log.append("longest sentence heard: \(most) words, ignored up to \(ignored), close to the name: \(like.sorted())")
        } catch { log.append("ERROR \(error.localizedDescription)") }
        listener.stop()
        return log.joined(separator: "\n")
    }

    static func report(audio: URL) async -> String {
        let clock = ContinuousClock(), listener = VoiceListener()
        let catalog = AppCatalog.scan()
        let parser = CommandParser(appNames: catalog.names)
        var log: [String] = []
        do {
            let setup = clock.now
            try await listener.startRecognizer(hints: catalog.names)
            log.append("ready after \(clock.now - setup)")
            let start = clock.now
            let router = PhraseRouter(listener: listener)
            router.isInstant = parser.canRunImmediately
            router.patience = { parser.parse($0).patience }
            router.onPhrase = { log.append("RUN at \(clock.now - start): “\($0)” -> \(parser.parse($0))") }
            listener.onProblem = { log.append("PROBLEM \($0)") }
            listener.onSpeechStart = { [old = listener.onSpeechStart] in old?(); log.append("  talking \(clock.now - start)") }
            defer { withExtendedLifetime(router) {} }
            let file = try AVAudioFile(forReading: audio)
            let frames = AVAudioFrameCount(file.processingFormat.sampleRate / 50)
            while file.framePosition < file.length,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) {
                try file.read(into: buffer, frameCount: frames)
                listener.append(buffer)
                let due = start + .seconds(Double(file.framePosition) / file.processingFormat.sampleRate)
                try await Task.sleep(until: due, clock: clock)
            }
            try await Task.sleep(for: .seconds(2))
        } catch { log.append("ERROR \(error.localizedDescription) \(error)") }
        listener.stop()
        return log.joined(separator: "\n") + "\n"
    }
}
#endif

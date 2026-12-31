#if NIMBLE_TOOLS
import AVFoundation
import NimbleCore

/// Plays a recording through the real listener at talking speed and logs what would run.
@MainActor
enum VoiceDiagnostics {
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

import AVFoundation
import NimbleCore
import Speech

/// A recognizer for one spoken command. A fresh one each time keeps commands separate.
@MainActor
final class Utterance {
    let input: AsyncStream<AnalyzerInput>.Continuation
    let format: AVAudioFormat
    var onText: ((String) -> Void)?

    private let analyzer: SpeechAnalyzer
    private var settled = ""
    /// Other ways the same sounds could be written, the likeliest first. They come with the text, so they cost no time.
    private(set) var guesses: [String] = []
    private static let guessesKept = 24
    private var reading: Task<Void, Error>?

    /// The Mac's speech helper can stop just as it's needed. A second try starts a new one.
    static func prepare(hints: [String], isAccurate: Bool = false) async throws -> Utterance {
        do { return try await make(hints: hints, isAccurate: isAccurate) } catch let problem as ActionError { throw problem } catch {
            NSLog("Nimble: starting to listen failed, trying again: %@", String(describing: error))
            return try await make(hints: hints, isAccurate: isAccurate)
        }
    }

    private static func make(hints: [String], isAccurate: Bool) async throws -> Utterance {
        guard let locale = await SpeechFiles.english() else {
            throw ActionError(message: "Speech recognition isn't available on this Mac.")
        }
        let transcriber = isAccurate
            ? SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
            : SpeechFiles.live(locale)
        try await SpeechFiles.getReady(transcriber, locale: locale)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw ActionError(message: "Your Mac's speech system didn't start. Try again.")
        }
        let context = AnalysisContext()
        context.contextualStrings[.general] = hints + ["Nimble"]
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.setContext(context)
        try await analyzer.prepareToAnalyze(in: format)
        let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: stream)
        return Utterance(analyzer: analyzer, transcriber: transcriber, input: input, format: format)
    }

    private init(analyzer: SpeechAnalyzer, transcriber: SpeechTranscriber,
                 input: AsyncStream<AnalyzerInput>.Continuation, format: AVAudioFormat) {
        self.analyzer = analyzer
        self.input = input
        self.format = format
        reading = Task { [weak self] in
            for try await result in transcriber.results { self?.receive(result) }
        }
    }

    private func receive(_ result: SpeechTranscriber.Result) {
        let text = settled + String(result.text.characters)
        if result.isFinal {
            let others = result.alternatives.dropFirst().map { String($0.characters) }
            // One part changed at a time keeps the list short.
            guesses = Array((guesses.map { $0 + String(result.text.characters) } + others.map { settled + $0 }).prefix(Self.guessesKept))
            settled = text
        }
        onText?(text.trimmingCharacters(in: .whitespaces))
    }

    /// Call when speech ends. Returns once every word is in.
    func finish() async throws -> String {
        input.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await reading?.value
        return settled.trimmingCharacters(in: .whitespaces)
    }

    func cancel() async {
        input.finish()
        reading?.cancel()
        await analyzer.cancelAndFinishNow()
    }
}

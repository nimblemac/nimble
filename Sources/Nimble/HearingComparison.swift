#if NIMBLE_TOOLS
import AVFoundation
import Speech

/// Transcribes recordings with different settings, to choose the most accurate.
enum HearingComparison {
    static func transcribe(_ url: URL, isFast: Bool, hints: [String], guesses: Bool = false) async throws -> (text: String, took: Duration) {
        let clock = ContinuousClock(), start = clock.now
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) else { return ("", .zero) }
        var options: Set<SpeechTranscriber.ReportingOption> = isFast ? [.volatileResults, .fastResults] : []
        if guesses { options.insert(.alternativeTranscriptions) }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [],
                                            reportingOptions: options, attributeOptions: [])
        _ = try await AssetInventory.reserve(locale: locale)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let context = AnalysisContext()
        context.contextualStrings[.general] = hints
        try await analyzer.setContext(context)
        let reading = Task {
            var text = ""
            for try await result in transcriber.results where result.isFinal {
                text += String(result.text.characters)
                if guesses { text += " {" + result.alternatives.map { String($0.characters) }.joined(separator: " | ") + "}" }
            }
            return text
        }
        if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: url)) {
            try await analyzer.finalizeAndFinish(through: end)
        } else { await analyzer.cancelAndFinishNow() }
        return (try await reading.value.trimmingCharacters(in: .whitespaces), clock.now - start)
    }
}
#endif

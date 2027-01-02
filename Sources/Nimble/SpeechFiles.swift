import NimbleCore
import Speech

/// Apple's English speech files. They belong to the Mac, and each app has to ask for them.
@MainActor
enum SpeechFiles {
    /// Gets a value from 0 to 1 while files are really downloading.
    static var onProgress: ((Double) -> Void)?
    private static var getting: Task<Bool, Error>?
    private static var knownEnglish: Locale?
    private static let progressStep: Duration = .milliseconds(300)
    private static let firstPause: Duration = .milliseconds(150)

    /// Call at launch, so the first words never wait for a download.
    static func warmUp() {
        Task {
            do {
                guard let locale = await english() else { return }
                await keep(locale)
                try await getReady(live(locale), locale: locale)
            } catch { NSLog("Nimble: speech files aren't ready yet: %@", error.localizedDescription) }
        }
    }

    static func english() async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        if let knownEnglish { return knownEnglish }
        knownEnglish = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
        return knownEnglish
    }

    /// Whether the Mac can listen right now. Don't ask `AssetInventory.status` instead: macOS stops its speech helper
    /// after a while, and from then on that says "not installed" until the app is opened again, while listening still works.
    /// Without the files there is no audio format to listen in.
    private static func canListen(_ transcriber: SpeechTranscriber) async -> Bool {
        await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) != nil
    }

    /// Tells macOS that Nimble uses the files, so it doesn't clear them away. Listening works without it too.
    private static func keep(_ locale: Locale) async {
        do { _ = try await AssetInventory.reserve(locale: locale) } catch {
            NSLog("Nimble: macOS didn't reserve the speech files: %@", error.localizedDescription)
        }
    }

    static func live(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults, .alternativeTranscriptions], attributeOptions: [])
    }

    static func getReady(_ transcriber: SpeechTranscriber, locale: Locale) async throws {
        if await canListen(transcriber) { return }
        let task = getting ?? Task { try await setup(transcriber, locale: locale).run() }
        getting = task
        defer { getting = nil }
        let isReady: Bool
        do { isReady = try await task.value } catch {
            NSLog("Nimble: getting the speech files failed: %@", String(describing: error))
            throw ActionError(message: "I couldn't download your Mac's English speech files. Check your internet, then try again.")
        }
        guard isReady else { throw ActionError(message: "Your Mac is still getting its English speech files. Try again in a minute.") }
    }

    private static func setup(_ transcriber: SpeechTranscriber, locale: Locale) -> SpeechSetup {
        SpeechSetup(isReady: { await canListen(transcriber) },
                    claim: { _ = try await AssetInventory.reserve(locale: locale) },
                    download: { try await download(transcriber) },
                    pause: { try await Task.sleep(for: firstPause * (1 << ($0 - 1))) })
    }

    private static func download(_ transcriber: SpeechTranscriber) async throws {
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else { return }
        let progress = request.progress
        let watching = Task {
            while !Task.isCancelled {
                try await Task.sleep(for: progressStep)
                onProgress?(progress.fractionCompleted)
            }
        }
        defer { watching.cancel() }
        try await request.downloadAndInstall()
    }
}

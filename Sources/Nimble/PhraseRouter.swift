import NimbleCore
import Foundation

/// Decides when enough has been said to act.
@MainActor
final class PhraseRouter {
    var onHeard: ((String) -> Void)?
    var onPhrase: ((String) -> Void)?
    /// Phrases with one clear meaning, run without waiting for silence.
    var isInstant: (String) -> Bool = { _ in false }
    /// How much longer to wait for more words. Nil means it is complete, so it runs at once.
    var patience: (String) -> Duration? = { _ in nil }

    /// Turns misheard words into what was meant, or gives them back as they are.
    var understand: (_ heard: String, _ guesses: [String]) -> String = { heard, _ in heard }

    /// Called while waiting for more words, so slow work can start early.
    var onLikely: (String) -> Void = { _ in }
    var onMoreWords: () -> Void = {}

    #if NIMBLE_TOOLS
    var onOverheard: ((String) -> Void)?
    #endif
    private let listener: VoiceListener
    private var buffer = PhraseBuffer()
    private var hasRunPart = false
    private var waiting: Task<Void, Never>?
    /// What was asked by name while the Mac plays, until no more words come.
    private var called = ""
    private static let calm: Duration = .milliseconds(900), unfinished: Duration = .seconds(2)
    private static let longestListen = 60

    init(listener: VoiceListener) {
        self.listener = listener
        listener.onText = { [weak self] in self?.heard($0) }
        listener.onSpeechStart = { [weak self] in
            guard let self, !self.listener.isMacPlaying else { return } // That was the music.
            waiting?.cancel()
            onMoreWords()
        }
        listener.onSpeechEnd = { [weak self] in self?.ended($0) }
    }

    private func heard(_ latest: String) {
        let all = buffer.text(with: latest)
        if listener.isMacPlaying { return overheard(all, latest) }
        let text = CallByName.withoutName(all)
        guard !text.isEmpty else { return }
        onHeard?(text)
        guard isInstant(text) else { return }
        buffer = buffer.ran(latest)
        hasRunPart = true
        onPhrase?(text)
    }

    private func ended(_ latest: String) {
        waiting?.cancel()
        let all = buffer.text(with: latest), guesses = listener.guesses.map { CallByName.withoutName(buffer.text(with: $0)) }
        buffer = PhraseBuffer()
        if listener.isMacPlaying {
            startOver()
            guard let said = CallByName.request(in: all), !said.isEmpty else { return }
            let request = understand(said, [])
            onHeard?(request)
            onPhrase?(request)
            return
        }
        let text = understand(CallByName.withoutName(all), guesses)
        guard !text.isEmpty else { return startOver() }
        onHeard?(text)
        guard let extraTime = patience(text) else { startOver(); onPhrase?(text); return }
        buffer = PhraseBuffer().keeping(text)
        onLikely(text)
        waiting = Task {
            // Hearing it again happens during the wait, not after it.
            async let again = hasRunPart ? nil : listener.hearAgain()
            try? await Task.sleep(for: extraTime)
            let better = await again
            guard !Task.isCancelled else { return } // They carried on talking.
            startOver()
            onPhrase?(better.map { understand($0, []) } ?? text)
        }
    }

    /// Music never goes quiet, so the request is over when no new words follow.
    private func overheard(_ all: String, _ latest: String) {
        #if NIMBLE_TOOLS
        onOverheard?(all)
        #endif
        guard let said = CallByName.request(in: all), !said.isEmpty else {
            if all.split(separator: " ").count > Self.longestListen { listener.cutSentence() }
            return
        }
        let request = understand(said, [])
        guard request != called else { return }
        called = request
        waiting?.cancel()
        onHeard?(request)
        if isInstant(request) { return run(request, latest) }
        let isUnfinished = !request.contains(" "), extraTime = patience(request) ?? .zero
        waiting = Task {
            // "Open" is not a request yet, so an unfinished one waits longer.
            try? await Task.sleep(for: Self.calm + (isUnfinished ? Self.unfinished : extraTime))
            guard !Task.isCancelled else { return }
            run(request, latest)
        }
    }

    private func run(_ request: String, _ latest: String) {
        buffer = buffer.ran(latest)
        hasRunPart = true
        called = ""
        onPhrase?(request)
    }

    private func startOver() {
        called = ""
        buffer = PhraseBuffer()
        hasRunPart = false
        listener.startNewSentence()
    }
}

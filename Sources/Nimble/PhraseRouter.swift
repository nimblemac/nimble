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

    /// Called while waiting for more words, so slow work can start early.
    var onLikely: (String) -> Void = { _ in }
    var onMoreWords: () -> Void = {}

    private let listener: VoiceListener
    private var buffer = PhraseBuffer()
    private var hasRunPart = false
    private var waiting: Task<Void, Never>?

    init(listener: VoiceListener) {
        self.listener = listener
        listener.onText = { [weak self] in self?.heard($0) }
        listener.onSpeechStart = { [weak self] in self?.waiting?.cancel(); self?.onMoreWords() }
        listener.onSpeechEnd = { [weak self] in self?.ended($0) }
    }

    private func heard(_ latest: String) {
        let text = buffer.text(with: latest)
        guard !text.isEmpty else { return }
        onHeard?(text)
        guard isInstant(text) else { return }
        buffer = buffer.ran(latest)
        hasRunPart = true
        onPhrase?(text)
    }

    private func ended(_ latest: String) {
        waiting?.cancel()
        let text = buffer.text(with: latest)
        buffer = PhraseBuffer()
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
            onPhrase?(better ?? text)
        }
    }

    private func startOver() {
        buffer = PhraseBuffer()
        hasRunPart = false
        listener.startNewSentence()
    }
}

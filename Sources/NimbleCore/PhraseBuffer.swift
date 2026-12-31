/// Joins speech split by a pause, and skips words that already ran.
public struct PhraseBuffer: Equatable, Sendable {
    private let earlier: String
    private let doneWords: Int

    public init() { self.init(earlier: "", doneWords: 0) }
    private init(earlier: String, doneWords: Int) {
        self.earlier = earlier
        self.doneWords = doneWords
    }

    public func text(with latest: String) -> String {
        let words = latest.split(separator: " ").filter { $0.contains { $0.isLetter || $0.isNumber } }.dropFirst(doneWords)
        let rest = doneWords > 0 && ["and", "then"].contains(words.first?.lowercased()) ? words.dropFirst() : words
        return ([earlier] + rest.map(String.init)).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The speaker paused mid-request, so keep these words for what comes next.
    public func keeping(_ latest: String) -> PhraseBuffer { PhraseBuffer(earlier: text(with: latest), doneWords: 0) }

    /// These words ran while the person was still talking.
    public func ran(_ latest: String) -> PhraseBuffer {
        PhraseBuffer(earlier: "", doneWords: latest.split(separator: " ").filter { $0.contains { $0.isLetter || $0.isNumber } }.count)
    }
}

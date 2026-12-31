public enum LabelMatch: Equatable, Sendable { case none, one(Int), many([Int]) }

/// Finds the on-screen control a person named. Ties are reported, never guessed.
public enum LabelMatcher {
    private static let kinds: Set<String> = ["button", "link", "tab", "icon", "menu", "checkbox", "field", "the"]

    public static func best(_ spoken: String, in labels: [String]) -> LabelMatch {
        let exact = match(words(spoken), in: labels)
        guard exact == .none else { return exact }
        return match(words(spoken).filter { !kinds.contains($0) }, in: labels)
    }

    private static func match(_ wanted: [String], in labels: [String]) -> LabelMatch {
        guard !wanted.isEmpty else { return .none }
        let scored = labels.enumerated().map { ($0.offset, score(wanted, words($0.element))) }
        guard let top = scored.map(\.1).max(), top > 0 else { return .none }
        let winners = scored.filter { $0.1 == top }.map(\.0)
        return winners.count == 1 ? .one(winners[0]) : .many(winners)
    }

    private static func score(_ wanted: [String], _ label: [String]) -> Int {
        if label == wanted { return 3 }
        if label.starts(with: wanted) { return 2 }
        return Set(wanted).isSubset(of: label) ? 1 : 0
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map { word in
            Phrasebook.numbers[String(word)].map(String.init) ?? String(word)
        }
    }
}

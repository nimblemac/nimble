import Foundation

/// "Open YouTube, actually open Wikipedia" means only the last one.
extension CommandParser {
    private static let turning = "(?:,|\\.|\\?)?\\s+(?:no,? no|no,? wait|wait,? no|no,? actually|actually,? no|actually|no,? sorry|sorry,? no|sorry|no,? i mean|i mean|i meant|or rather|on second thought|scratch that|forget that|never mind|nevermind|cancel that|no)(?:,|\\.)?\\s+(.+)$"

    /// What they ended up asking for, or nil when they never changed their mind.
    func lastWish(in request: String) -> String? {
        let text = request.replacing("’", with: "'")
        guard let regex = try? NSRegularExpression(pattern: Self.turning, options: .caseInsensitive),
              let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let whole = Range(found.range, in: text), let rest = Range(found.range(at: 1), in: text) else { return nil }
        let first = String(text[..<whole.lowerBound]), next = String(text[rest])
        guard isKnown(first) else { return nil } // Otherwise "actually" may be part of a message or a search.
        if let later = lastWish(in: next) { return later }
        if isKnown(next) || Self.isNewRequest(next) { return next }
        // "Open YouTube, no, Wikipedia" leaves out the verb.
        guard let verb = Self.normalize(first).split(separator: " ").first else { return nil }
        let complete = "\(verb) \(next)"
        return isKnown(complete) ? complete : nil
    }

    /// Opens or finds something without the AI. Typing and emails are left out, because their words are the person's own.
    private func isKnown(_ text: String) -> Bool {
        switch parse(text) {
        case .local(let commands): !commands.contains { if case .type = $0 { true } else { false } }
        case .headStart, .localThenAsk: true
        case .empty, .needsAI, .write, .reply: false
        }
    }
}

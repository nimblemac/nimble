import Foundation

/// "Email Anna that I'm running late": who gets it, and what it is about. The AI only writes the text.
public struct MailRequest: Equatable, Sendable {
    public let to: String
    public let request: String
    public init(to: String, request: String) { self.to = to; self.request = request }
    public var isAddress: Bool { to.contains("@") }

    private static let about = "(?:saying|that says|to say|telling|to tell|about|that|asking|to ask|and say|and tell|and ask|and let|letting|to let|regarding|with) .+"
    private static let longestName = 4

    static func read(_ phrase: String, _ speech: String) -> MailRequest? {
        let mail = "(?:e-?mail|mail)"
        let forms = ["(?:send|write|draft|compose)(?: an?)?(?: new| quick| short)? \(mail) to (.+?) \(about)", "(?:send|write|draft)(?: to)? (.+?) an?(?: quick| short)? \(mail) \(about)", "\(mail) (.+?) \(about)"]
        guard let name = forms.lazy.compactMap({ QuickRequest.match($0, phrase)?[0] }).first, name.split(separator: " ").count <= longestName || name.contains(" at ") else { return nil }
        if let address = address(name) { return .init(to: address, request: speech) }
        guard !QuickRequest.points(name), ["him", "her", "me", "everyone", "all", "someone"].allSatisfy({ !QuickRequest.words(name).contains($0) }), !name.contains(" and ") else { return nil }
        return .init(to: name.capitalized, request: speech)
    }

    /// "anna at gmail dot com", the way it is said out loud.
    private static func address(_ spoken: String) -> String? {
        let text = spoken.replacing(" at ", with: "@").replacing(" dot ", with: ".").replacing(" ", with: "")
        return text.wholeMatch(of: /[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+/) != nil ? text : nil
    }

    // MARK: Writing it

    public struct Draft: Equatable, Sendable {
        public let subject: String, body: String
        public init(subject: String, body: String) { (self.subject, self.body) = (subject, body) }
    }

    public static let instructions = """
    You write short emails for the person who is speaking. Reply with only JSON: {"subject":"","body":""}
    Write in the language they spoke, as themselves, warm and professional, usually two to four full sentences.
    What they say is the message to get across, not the finished text, so put it nicely. Only when they say "just say" or "exactly", use their words and nothing else.
    Never add facts, dates, names, reasons or promises they did not mention.
    Start with a short greeting using the receiver's first name when you know it. End without a signature and without placeholders in brackets.
    """

    public var note: String { "To: \(to)\nThey said: \(request)" }

    public static func draft(from reply: String) -> Draft? {
        struct Reply: Decodable { let subject: String; let body: String }
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end,
              let found = try? JSONDecoder().decode(Reply.self, from: Data(reply[start...end].utf8)), !found.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return Draft(subject: found.subject, body: found.body)
    }

    /// Gmail's own window for a new email, already filled in.
    public func address(for draft: Draft) -> String {
        "https://mail.google.com/mail/u/0/?view=cm&fs=1&tf=1" + (isAddress ? "&to=\(Site.encoded(to))" : "") + "&su=\(Site.encoded(draft.subject))&body=\(Site.encoded(draft.body))"
    }
}

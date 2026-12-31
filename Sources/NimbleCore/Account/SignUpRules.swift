import Foundation

/// Quick checks before anything is sent. The server checks again.
public enum SignUpRules {
    public static let shortestPassword = 10
    public static let codeLength = 6

    public static func cleanEmail(_ text: String) -> String? {
        let email = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."), !parts[1].hasPrefix("."), !parts[1].hasSuffix("."),
              !email.contains(where: \.isWhitespace) else { return nil }
        return email
    }

    public static func problem(with password: String, email: String) -> String? {
        if password.count < shortestPassword { return "Use at least \(shortestPassword) characters." }
        if Set(password).count < 5 { return "That's too easy to guess." }
        let name = email.split(separator: "@").first.map { $0.lowercased() } ?? ""
        if name.count > 3, password.lowercased().contains(name) { return "Leave your email out of your password." }
        return nil
    }

    /// What they still have to tick before an account can be made, or nil.
    public static func missingTick(acceptsTerms: Bool, isAdult: Bool) -> String? {
        if !acceptsTerms { return "Tick the box to accept the terms first." }
        return isAdult ? nil : "Tick the box to say you're 18 or older first."
    }

    public static func cleanCode(_ text: String) -> String? {
        let digits = text.filter { $0.isASCII && $0.isNumber }
        return digits.count == codeLength ? digits : nil
    }
}

/// What they agreed to, saved with the account. It only exists when both boxes were ticked, so sign-up can't skip them.
/// The website sends the same two values. Where they heard about Nimble comes along only if they answered that.
public struct SignUpConsent: Encodable, Equatable, Sendable {
    public let terms: String
    private let isAdult: Bool
    private let answers: SetupAnswers

    private enum CodingKeys: String, CodingKey { case terms = "accepted_terms", isAdult = "confirmed_adult", goal, heardFrom = "heard_from", work, hasLargeText = "larger_text" }

    public init?(terms: String, acceptsTerms: Bool, isAdult: Bool, answers: SetupAnswers = .init()) {
        guard SignUpRules.missingTick(acceptsTerms: acceptsTerms, isAdult: isAdult) == nil else { return nil }
        self.terms = terms
        self.isAdult = isAdult
        self.answers = answers
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(terms, forKey: .terms)
        try box.encode(isAdult, forKey: .isAdult)
        try box.encodeIfPresent(answers.goal?.rawValue, forKey: .goal)
        try box.encodeIfPresent(answers.heardFrom, forKey: .heardFrom)
        try box.encodeIfPresent(answers.work, forKey: .work)
        try box.encodeIfPresent(answers.hasLargeText, forKey: .hasLargeText)
    }
}

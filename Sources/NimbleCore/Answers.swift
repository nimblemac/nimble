import Foundation

/// What someone does. Nobody has to say.
public enum Work: String, CaseIterable, Codable, Sendable {
    case work, study, retired, other

    public var title: String {
        switch self {
        case .work: "I work"
        case .study: "I study"
        case .retired: "I’m retired"
        case .other: "Something else"
        }
    }
}

/// The quick questions at the start. They are saved with the account, and skipped ones are left out.
public struct SetupAnswers: Equatable, Sendable {
    public let goal: Goal?, heardFrom: HeardFrom?, work: Work?, hasLargeText: Bool?
    public init(goal: Goal? = nil, heardFrom: HeardFrom? = nil, work: Work? = nil, hasLargeText: Bool? = nil) {
        self.goal = goal; self.heardFrom = heardFrom; self.work = work; self.hasLargeText = hasLargeText
    }
}

public enum CancelReason: String, CaseIterable, Codable, Sendable {
    case price, broken, unneeded, other

    public var title: String {
        switch self {
        case .price: "It’s too expensive"
        case .broken: "It didn’t work well for me"
        case .unneeded: "I don’t need it"
        case .other: "Something else"
        }
    }
}

/// One question, once, after someone has used Nimble enough to have an opinion.
public enum ReviewTime {
    static let commands = 20
    public static func isDue(commands done: Int, hasAsked: Bool) -> Bool { !hasAsked && done >= commands }
}

public struct Review: Encodable, Equatable, Sendable {
    static let longest = 600, longestName = 40
    public let stars: Int, words: String, mayShow: Bool, name: String

    private enum CodingKeys: String, CodingKey { case stars = "p_stars", words = "p_words", mayShow = "p_may_show", name = "p_name" }

    /// Nil when there are no stars, or when it may be shown but has no name.
    public init?(stars: Int, words: String, mayShow: Bool, name: String) {
        let first = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestName))
        guard (1...5).contains(stars), !mayShow || !first.isEmpty else { return nil }
        self.stars = stars
        self.words = String(words.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longest))
        self.mayShow = mayShow
        self.name = mayShow ? first : ""
    }
}

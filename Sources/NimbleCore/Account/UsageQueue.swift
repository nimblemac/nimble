import Foundation

/// All that leaves the Mac: three numbers, named the way the server expects them.
public struct UsageCount: Codable, Equatable, Sendable {
    /// AI replies, the tokens they used, and everything Nimble finished, with or without AI.
    public let requests: Int, tokens: Int, done: Int
    private enum CodingKeys: String, CodingKey { case requests = "p_requests", tokens = "p_tokens", done = "p_done" }

    public init(requests: Int = 0, tokens: Int = 0, done: Int = 0) { self.requests = requests; self.tokens = tokens; self.done = done }

    /// Counts saved by version 1.5 and older have no "done".
    public init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        self.init(requests: try saved.decode(Int.self, forKey: .requests), tokens: try saved.decode(Int.self, forKey: .tokens),
                  done: try saved.decodeIfPresent(Int.self, forKey: .done) ?? 0)
    }

    var isEmpty: Bool { requests == 0 && tokens == 0 && done == 0 }
    static func + (a: Self, b: Self) -> Self { .init(requests: a.requests + b.requests, tokens: a.tokens + b.tokens, done: a.done + b.done) }
    static func - (a: Self, b: Self) -> Self { .init(requests: max(0, a.requests - b.requests), tokens: max(0, a.tokens - b.tokens), done: max(0, a.done - b.done)) }
}

/// Counts waiting to be added to one person's account.
public struct UsageQueue: Codable, Equatable, Sendable {
    public static let pause: TimeInterval = 15 * 60
    /// The most the server takes in one call.
    static let mostRequests = 2000, mostTokens = 50_000_000

    public let person: String
    let waiting: UsageCount
    let lastTry: Date?

    public init(person: String) { self.init(person: person, waiting: UsageCount(), lastTry: nil) }
    private init(person: String, waiting: UsageCount, lastTry: Date?) {
        self.person = person; self.waiting = waiting; self.lastTry = lastTry
    }

    /// Another person starts from nothing, so counts never land on the wrong account.
    public func owned(by person: String) -> Self { person == self.person ? self : Self(person: person) }

    public func adding(tokens: Int) -> Self {
        puttingBack(UsageCount(requests: 1, tokens: min(max(0, tokens), Self.mostTokens)))
    }

    public func addingDone() -> Self { puttingBack(UsageCount(done: 1)) }

    public func next(for person: String, at now: Date, isLaunch: Bool = false) -> UsageCount? {
        guard person == self.person, !waiting.isEmpty else { return nil }
        if !isLaunch, let lastTry, (0..<Self.pause).contains(now.timeIntervalSince(lastTry)) { return nil }
        return UsageCount(requests: min(waiting.requests, Self.mostRequests), tokens: min(waiting.tokens, Self.mostTokens),
                          done: min(waiting.done, Self.mostRequests))
    }

    /// Taken out before sending, so a crash or a lost answer can never count anything twice.
    public func taking(_ count: UsageCount, at now: Date) -> Self { Self(person: person, waiting: waiting - count, lastTry: now) }
    public func puttingBack(_ count: UsageCount) -> Self { Self(person: person, waiting: waiting + count, lastTry: lastTry) }

    /// Only when the server surely didn't count it. A gateway error or a timeout can hide a success.
    public static func shouldRetry(status: Int) -> Bool {
        (300..<500).contains(status) && status != 408 || status == 500 || status == 503
    }

    public static func shouldRetry(_ error: Error) -> Bool {
        guard let error = error as? URLError else { return false }
        return [.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .secureConnectionFailed,
                .dataNotAllowed, .internationalRoamingOff].contains(error.code)
    }
}

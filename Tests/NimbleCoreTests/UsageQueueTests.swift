import Foundation
import Testing
@testable import NimbleCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func queue(_ tokens: Int...) -> UsageQueue { tokens.reduce(UsageQueue(person: "a")) { $0.adding(tokens: $1) } }

@Test func onlyTheCountsAreSent() throws {
    let count = try #require(queue(120, 30).next(for: "a", at: start))
    let sent = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(count)) as? [String: Int])
    #expect(sent == ["p_requests": 2, "p_tokens": 150, "p_done": 0])
}

@Test func nothingToSendMeansNoCall() {
    #expect(UsageQueue(person: "a").next(for: "a", at: start) == nil)
}

@Test func countsNeverLandOnAnotherAccount() {
    #expect(queue(10).next(for: "b", at: start) == nil)
    #expect(queue(10).owned(by: "b") == UsageQueue(person: "b"))
    #expect(queue(10).owned(by: "a") == queue(10))
}

@Test func sendsAtMostEveryFifteenMinutesExceptAtLaunch() throws {
    let count = try #require(queue(10).next(for: "a", at: start))
    let later = queue(10).taking(count, at: start).adding(tokens: 5)
    #expect(later.next(for: "a", at: start + 899) == nil)
    #expect(later.next(for: "a", at: start + 899, isLaunch: true) == UsageCount(requests: 1, tokens: 5))
    #expect(later.next(for: "a", at: start + 900) == UsageCount(requests: 1, tokens: 5))
    #expect(later.next(for: "a", at: start - 60) != nil) // The clock was moved back.
}

@Test func sentCountsAreGoneAndLaterOnesStay() throws {
    let before = queue(10, 20)
    let count = try #require(before.next(for: "a", at: start))
    #expect(before.adding(tokens: 7).taking(count, at: start).waiting == UsageCount(requests: 1, tokens: 7))
}

@Test func refusedCountsGoBackWithoutLosingNewOnes() throws {
    let count = try #require(queue(10).next(for: "a", at: start))
    let after = queue(10).taking(count, at: start).adding(tokens: 5).puttingBack(count)
    #expect(after.waiting == UsageCount(requests: 2, tokens: 15))
    #expect(after.next(for: "a", at: start + 60) == nil)
}

@Test func bigQueuesAreSplitToFitTheServer() throws {
    var left = UsageQueue(person: "a").puttingBack(UsageCount(requests: 4500, tokens: 120_000_000))
    var sent: [UsageCount] = []
    while let count = left.next(for: "a", at: start, isLaunch: true) { sent.append(count); left = left.taking(count, at: start) }
    #expect(sent.allSatisfy { $0.requests <= 2000 && $0.tokens <= 50_000_000 })
    #expect(sent.map(\.requests).reduce(0, +) == 4500 && sent.map(\.tokens).reduce(0, +) == 120_000_000)
}

@Test func strangeTokenCountsCantBreakTheQueue() {
    #expect(queue(-5).waiting == UsageCount(requests: 1, tokens: 0))
    #expect(queue(.max, .max).waiting.tokens == 100_000_000)
}

@Test func queueSurvivesARestart() throws {
    let saved = queue(10).taking(UsageCount(requests: 0, tokens: 1), at: start)
    #expect(try JSONDecoder().decode(UsageQueue.self, from: JSONEncoder().encode(saved)) == saved)
}

@Test(arguments: [301, 400, 401, 404, 429, 500, 503]) func refusedAnswersAreTriedAgain(status: Int) {
    #expect(UsageQueue.shouldRetry(status: status))
}

/// These may have been counted already, so trying again could count twice.
@Test(arguments: [0, 200, 204, 408, 502, 504, 522]) func countedOrUnclearAnswersAreNot(status: Int) {
    #expect(!UsageQueue.shouldRetry(status: status))
}

@Test func onlyFailuresBeforeSendingAreTriedAgain() {
    #expect(UsageQueue.shouldRetry(URLError(.notConnectedToInternet)))
    #expect(UsageQueue.shouldRetry(URLError(.cannotFindHost)))
    #expect(!UsageQueue.shouldRetry(URLError(.timedOut)))
    #expect(!UsageQueue.shouldRetry(URLError(.networkConnectionLost)))
    #expect(!UsageQueue.shouldRetry(CancellationError()))
}

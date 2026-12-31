import Foundation
import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Safari", "Notes"])

@Test(arguments: ["Undo that.", "undo this", "take that back", "Nimble, put it back", "please undo what you did"])
func takingBackNeedsNoAI(phrase: String) {
    #expect(parser.parse(phrase.replacingOccurrences(of: ",", with: "")) == .local([.undoLast]))
}

/// "Undo" by itself stays the normal undo in whatever app is open, and waits in case "that" follows.
@Test func undoAloneIsTheKeyboardOne() {
    #expect(parser.parse("undo") == .local([.press(.init("z", [.command]))]))
    #expect(!parser.canRunImmediately("undo"))
    #expect(parser.canRunImmediately("undo that"))
}

@Test func giftsAreReadAsAPlanThatEnds() throws {
    let data = Data(#"[{"status":"active","trial_end":null,"current_period_end":"2027-12-31T10:00:00+00:00","cancel_at_period_end":true,"billing_interval":"gift"}]"#.utf8)
    let plan = try #require(try Subscription.decode(data))
    #expect(plan.isGift && plan.isEnding && !plan.isMember && plan.periodEnd != nil)
    #expect(Access.decide(plan, checked: .now, now: .now) == .paid)
}

@Test func finishedThingsAreCountedOnTheirOwn() {
    let queue = UsageQueue(person: "a").addingDone().addingDone().adding(tokens: 5)
    #expect(queue.next(for: "a", at: .now) == UsageCount(requests: 1, tokens: 5, done: 2))
}

@Test func countsSavedByOlderVersionsStillLoad() throws {
    let old = Data(#"{"person":"a","waiting":{"p_requests":3,"p_tokens":9}}"#.utf8)
    #expect(try JSONDecoder().decode(UsageQueue.self, from: old).waiting == UsageCount(requests: 3, tokens: 9, done: 0))
}

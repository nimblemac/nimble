import Foundation
import Testing
@testable import NimbleCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private func plan(_ status: String, trialDays: Double? = nil) -> Subscription {
    .init(status: status, trialEnd: trialDays.map { now.addingTimeInterval($0 * 86_400) }, periodEnd: nil, isEnding: false)
}

@Test func accessFollowsThePlan() {
    #expect(Access.decide(plan("trialing", trialDays: 6.2), checked: now, now: now) == .trial(daysLeft: 7))
    #expect(Access.decide(plan("active"), checked: now, now: now) == .paid)
    #expect(Access.decide(plan("free"), checked: now, now: now) == .free)
    #expect(Access.free.isAllowed)
    #expect(Access.decide(plan("past_due"), checked: now, now: now).isAllowed)
    #expect(!Access.decide(plan("canceled"), checked: now, now: now).isAllowed)
    #expect(!Access.decide(plan("something_new"), checked: now, now: now).isAllowed)
    #expect(Access.decide(nil, checked: now, now: now) == .none)
}

@Test func offlinePeopleKeepWorkingForAWhileButNotForever() {
    #expect(Access.decide(plan("active"), checked: now.addingTimeInterval(-2 * 86_400), now: now) == .paid)
    #expect(Access.decide(plan("active"), checked: now.addingTimeInterval(-4 * 86_400), now: now) == .unchecked)
    #expect(Access.decide(plan("active"), checked: now.addingTimeInterval(86_400), now: now) == .unchecked)
    #expect(Access.decide(plan("active"), checked: nil, now: now) == .unchecked)
}

@Test func readsTheServersPlanRow() throws {
    let row = Data(#"[{"status":"trialing","trial_end":"2027-01-03T10:00:00+00:00","current_period_end":"2027-01-03T10:00:00.123+00:00","cancel_at_period_end":true}]"#.utf8)
    let plan = try #require(try Subscription.decode(row))
    #expect(plan.status == "trialing" && plan.isEnding && plan.trialEnd != nil && plan.periodEnd != nil)
    #expect(try Subscription.decode(Data("[]".utf8)) == nil)
}

@Test func signUpRulesCatchMistakesEarly() {
    #expect(SignUpRules.cleanEmail("  Sam@Example.com ") == "sam@example.com")
    for bad in ["sam", "sam@", "@x.com", "a b@x.com", "a@x", "a@.com", "a@@x.com"] { #expect(SignUpRules.cleanEmail(bad) == nil) }
    #expect(SignUpRules.problem(with: "short", email: "a@b.c") != nil)
    #expect(SignUpRules.problem(with: "aaaaaaaaaaaa", email: "a@b.c") != nil)
    #expect(SignUpRules.problem(with: "samuel-12345", email: "samuel@b.c") != nil)
    #expect(SignUpRules.problem(with: "quiet green ladder", email: "samuel@b.c") == nil)
    #expect(SignUpRules.cleanCode(" 123 456") == "123456" && SignUpRules.cleanCode("12345") == nil)
}

@Test func onlyAdultsWhoAcceptTheTermsCanSignUp() {
    #expect(SignUpConsent(terms: "2026-12-31", acceptsTerms: true, isAdult: true) != nil)
    #expect(SignUpConsent(terms: "2026-12-31", acceptsTerms: true, isAdult: false) == nil)
    #expect(SignUpConsent(terms: "2026-12-31", acceptsTerms: false, isAdult: true) == nil)
    #expect(SignUpRules.missingTick(acceptsTerms: true, isAdult: true) == nil)
    #expect(SignUpRules.missingTick(acceptsTerms: false, isAdult: true)?.contains("terms") == true)
    #expect(SignUpRules.missingTick(acceptsTerms: true, isAdult: false)?.contains("18 or older") == true)
}

/// The website sends the same two values, and `true` has to be a real true, not text.
@Test func consentIsSentLikeTheWebsiteSendsIt() throws {
    let consent = try #require(SignUpConsent(terms: "2026-12-31", acceptsTerms: true, isAdult: true))
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    #expect(String(decoding: try encoder.encode(consent), as: UTF8.self) == #"{"accepted_terms":"2026-12-31","confirmed_adult":true}"#)
}

@Test func comparesVersionsByNumber() {
    #expect(Release.isNewer("1.10", than: "1.9") && !Release.isNewer("1.0", than: "1.0"))
}

@Test func onlyPlainVersionNumbersCount() {
    for good in ["1.1", "1.1.0", "2.10.3"] { #expect(Release(version: good).isWellFormed) }
    for bad in ["", "1", "1.1 <b>", "v1.1", "1..2", "99999.1"] { #expect(!Release(version: bad).isWellFormed) }
}

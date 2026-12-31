import Foundation
import Testing
@testable import NimbleCore

@Test func theYearlyDealIsAsGoodAsItSays() {
    let monthly = 12.0, yearly = 96.0
    #expect(PlanOffer.monthly.price == "$12 a month" && PlanOffer.yearly.price == "$96 a year")
    #expect(PlanOffer.yearly.perMonth == "$\(Int(yearly / 12)) a month")
    #expect(PlanOffer.yearly.badge == "Save \(Int((1 - yearly / (monthly * 12)) * 100))%")
    #expect(PlanOffer.allCases.first == .yearly)
}

@Test func readsWhichPlanSomeoneHas() throws {
    let yearly = try #require(try Subscription.decode(Data(#"[{"status":"active","billing_interval":"year"}]"#.utf8)))
    #expect(yearly.offer == .yearly)
    let older = try #require(try Subscription.decode(Data(#"[{"status":"active"}]"#.utf8)))
    #expect(older.offer == .monthly)
    // Saved by an older version of the app.
    #expect(try JSONDecoder().decode(Subscription.self, from: Data(#"{"status":"active","isEnding":false}"#.utf8)).offer == .monthly)
}

@Test func theCopyOfYourDataIsReadable() throws {
    let copy = DataCopy(email: "sam@example.com", plan: nil, settings: ["shortcut": "Option + Space"], aiRepliesThisMonth: 3, aiTokensThisMonth: 900, savedAt: Date(timeIntervalSince1970: 0))
    let text = String(decoding: try copy.file(), as: UTF8.self)
    #expect(text.contains("sam@example.com") && text.contains("Option + Space") && text.contains("1970-01-01"))
}

@Test func teamPlansShowTheRightPriceToTheRightPeople() throws {
    func plan(_ json: String) throws -> Subscription { try #require(try Subscription.decode(Data("[\(json)]".utf8))) }
    #expect(!PlanOffer.personal.contains(.team))
    let team = PlanOffer.team
    #expect(![team.title, team.perMonth, team.charged, team.price].contains { $0.contains("$") }, "companies agree on a price in a meeting")
    let payer = try plan(#"{"status":"active","billing_interval":"team"}"#), member = try plan(#"{"status":"active","billing_interval":"member"}"#)
    #expect(payer.offer == .team && !payer.isMember && member.isMember)
    #expect(Access.decide(member, checked: .now, now: .now) == .paid)
    let full = try plan(#"{"status":"team_full"}"#)
    #expect(full.isTeamFull && Access.decide(full, checked: .now, now: .now) == .none)
}

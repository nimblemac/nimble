import Foundation
import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Notes", "Calculator", "Safari", "Music", "Calendar", "Messages", "System Settings"])

@Test func thereAreExactlyTenFreeCommands() {
    var free = FreeCommands(used: 0)
    #expect(free.left == 10 && !free.isFinished)
    for _ in 0..<10 { free = free.afterOne() }
    #expect(free.left == 0 && free.isFinished)
    #expect(free.afterOne().left == 0 && FreeCommands(used: 99).left == 0 && FreeCommands(used: -3).left == 10)
}

@Test(arguments: Ideas.instant.flatMap(\.phrases)) func everyIdeaSaidToNeedNoAIReallyNeedsNone(_ phrase: String) {
    guard case .local = parser.parse(phrase) else { Issue.record("“\(phrase)” would ask the AI"); return }
}

@Test(arguments: Ideas.needsAI) func everyIdeaSaidToNeedAIReallyDoes(_ phrase: String) {
    switch parser.parse(phrase) {
    case .needsAI, .headStart: break
    default: Issue.record("“\(phrase)” works without the AI")
    }
}

@Test func everydayGoalExamplesNeedNoAI() {
    for phrase in Goal.everyday.examples {
        guard case .local = parser.parse(phrase) else { Issue.record("“\(phrase)” would ask the AI"); continue }
    }
}

@Test func whereTheyHeardIsSavedOnlyWhenTheySaidSo() throws {
    let said = try #require(SignUpConsent(terms: "t", acceptsTerms: true, isAdult: true, heardFrom: .tiktok))
    let quiet = try #require(SignUpConsent(terms: "t", acceptsTerms: true, isAdult: true))
    #expect(String(decoding: try JSONEncoder().encode(said), as: UTF8.self).contains("\"heard_from\":\"tiktok\""))
    #expect(!String(decoding: try JSONEncoder().encode(quiet), as: UTF8.self).contains("heard_from"))
}

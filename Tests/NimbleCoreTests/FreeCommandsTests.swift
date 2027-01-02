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
    case .needsAI, .headStart, .write, .reply: break
    default: Issue.record("“\(phrase)” works without the AI")
    }
}

@Test func everydayGoalExamplesNeedNoAI() {
    for phrase in Goal.everyday.examples {
        guard case .local = parser.parse(phrase) else { Issue.record("“\(phrase)” would ask the AI"); continue }
    }
}

@Test func whereTheyHeardIsSavedOnlyWhenTheySaidSo() throws {
    let said = try #require(SignUpConsent(terms: "t", acceptsTerms: true, isAdult: true, answers: SetupAnswers(heardFrom: .tiktok)))
    let quiet = try #require(SignUpConsent(terms: "t", acceptsTerms: true, isAdult: true))
    #expect(String(decoding: try JSONEncoder().encode(said), as: UTF8.self).contains("\"heard_from\":\"tiktok\""))
    #expect(!String(decoding: try JSONEncoder().encode(quiet), as: UTF8.self).contains("heard_from"))
}

/// Everything the website's questions page says works without an AI.
@Test(arguments: ["open Notes", "check my email", "write an email", "find hotels in Rome", "turn the volume down", "move this to the left", "move this to the right", "scroll down",
                  "open YouTube", "open nimblemac dot com", "search the web for pasta recipes", "search YouTube for jazz", "full screen", "center window", "pause the music", "next song",
                  "turn it up", "louder", "mute", "show numbers", "click five", "take a screenshot", "open Bluetooth settings", "open sound settings", "open my downloads", "open my documents",
                  "open my pictures", "directions to the airport", "what’s the weather tomorrow?", "open Notes and move window left", "stop", "undo", "type hello there"])
func theQuestionsPageOnlyPromisesWhatWorks(_ phrase: String) {
    let parser = CommandParser(appNames: ["Notes", "Mail", "Calendar"])
    guard case .local = parser.parse(phrase) else { Issue.record("\(phrase) needs an AI"); return }
}

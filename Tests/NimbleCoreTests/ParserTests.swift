import Foundation
import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Safari", "Notes", "Google Chrome", "Visual Studio Code", "Mail"])

@Test(arguments: [
    ("Open Safari.", Command.openApp("Safari")),
    ("hey can you please open chrome", .openApp("Google Chrome")),
    ("switch to notes", .openApp("Notes")),
    ("quit mail", .quitApp("Mail")),
    ("scroll down", .scroll(.down, .page)),
    ("scroll up a little", .scroll(.up, .small)),
    ("scroll to the bottom", .scroll(.down, .end)),
    ("click Sign In", .click("sign in")),
    ("click 12", .clickNumber(12)),
    ("click number three", .clickNumber(3)),
    ("show numbers", .showNumbers),
    ("move window to the left", .placeWindow(.left)),
    ("full screen", .placeWindow(.full)),
    ("new tab", .press(.init("t", [.command]))),
    ("press command shift t", .press(.init("t", [.command, .shift]))),
    ("press enter", .press(.init("return"))),
    ("go to github.com", .openURL("https://github.com")),
    ("search for cheap flights", .searchWeb("cheap flights")),
    ("volume up", .volume(.up)),
    ("stop", .stop),
])
func parsesLocally(phrase: String, expected: Command) {
    #expect(parser.parse(phrase) == .local([expected]))
}

@Test func keepsCaseAndPunctuationWhenTyping() {
    #expect(parser.parse("type Hello Sam, and then call me.") == .local([.type("Hello Sam, and then call me.")]))
}

@Test func splitsCompoundCommands() {
    #expect(parser.parse("open safari and search for cats and dogs")
        == .local([.openApp("Safari"), .searchWeb("cats and dogs")]))
}

@Test(arguments: ["open the budget file from last week", "open safari and find me a nice hotel"])
func sendsHarderRequestsToAI(phrase: String) {
    #expect(parser.parse(phrase) == .needsAI(phrase))
}

@Test func ignoresEmptySpeech() { #expect(parser.parse("  ... ") == .empty) }

@Test func onlyUnambiguousPhrasesRunBeforeAPause() {
    #expect(parser.canRunImmediately("stop"))
    #expect(!parser.canRunImmediately("new tab")) // "New tab and go to YouTube" is one request.
    #expect(!parser.canRunImmediately("click sign"))
    #expect(!parser.canRunImmediately("search for cheap"))
    #expect(!parser.canRunImmediately("open safari"))
}

@Test func whatThePersonSaysJustHappens() {
    let calm = RiskPolicy(frontmostBundleID: "com.apple.Safari")
    let chat = RiskPolicy(frontmostBundleID: "com.apple.MobileSMS")
    #expect(!calm.needsConfirmation(.click("Send")))
    #expect(!calm.needsConfirmation(.click("Delete permanently")))
    #expect(calm.needsConfirmation(.click("Place your order")))
    #expect(!calm.needsConfirmation(.click("Sender details")))
    #expect(!calm.needsConfirmation(.press(.init("return"))))
    #expect(!chat.needsConfirmation(.press(.init("return"))))
    #expect(!chat.needsConfirmation(.type("hi\n")))
}

@Test func parsingIsFast() {
    let clock = ContinuousClock()
    let time = clock.measure { for _ in 0..<1000 { _ = parser.parse("open safari and search for cats") } }
    print("PARSE average:", time / 1000)
    #expect(time / 1000 < .milliseconds(5))
}

@Test func forgivesCommonMishearings() {
    #expect(parser.parse("Clig 12.") == .local([.clickNumber(12)]))
    #expect(parser.parse("Open Notes and New Tag.") == .local([.openApp("Notes"), .press(.init("t", [.command]))]))
    #expect(parser.parse("Search for. cheap flights") == .local([.searchWeb("cheap flights")]))
}

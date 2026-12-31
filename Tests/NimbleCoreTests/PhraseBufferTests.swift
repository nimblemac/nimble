import Testing
@testable import NimbleCore

@Test func joinsARequestSplitByAPause() {
    #expect(PhraseBuffer().keeping("Search for.").text(with: "cheap flights") == "Search for. cheap flights")
}
@Test func skipsWordsThatAlreadyRan() {
    let buffer = PhraseBuffer().ran("New tab")
    #expect(buffer.text(with: "New tab.") == "")
    #expect(buffer.text(with: "New tab and scroll down.") == "scroll down.")
}
@Test func dropsStrayPunctuation() { #expect(PhraseBuffer().text(with: "... Type hello.") == "Type hello.") }

import Testing
@testable import NimbleCore

@Test func soundFromAVideoIsNotARequest() { #expect(CallByName.request(in: "now open the lid and search for the screws") == nil) }
@Test func findsTheRequestAfterTheName() {
    #expect(CallByName.request(in: "Nimble, open Safari.") == "open Safari.")
    #expect(CallByName.request(in: "and then you stir it nimble pause the music") == "pause the music")
}
@Test func theLastCallCounts() { #expect(CallByName.request(in: "Nimble open. Nimble, open Notes") == "open Notes") }
@Test func aNameAloneWaitsForMore() { #expect(CallByName.request(in: "Nimble.") == "") }
@Test func theNameIsLeftOutOfARequest() {
    #expect(CallByName.withoutName("Hey Nimble, open Notes") == "open Notes")
    #expect(CallByName.withoutName("Nimble, open Notes") == "open Notes")
    #expect(CallByName.withoutName("Open Nimble") == "Open Nimble")
    #expect(CallByName.withoutName("Okay") == "Okay")
}
@Test func halfHeardNamesCount() {
    #expect(CallByName.request(in: "Nim open Notes") == "open Notes")
    #expect(CallByName.request(in: "Nimbo, open Notes") == "open Notes")
    #expect(CallByName.request(in: "a number of names") == nil)
}

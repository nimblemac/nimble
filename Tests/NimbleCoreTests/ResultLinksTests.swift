import Foundation
import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Safari", "Notes"])
private func link(_ text: String) -> URL? { URL(string: text) }
private let videos = URL(string: "https://www.youtube.com/results?search_query=cats")!

@Test("Playing something needs no AI at all", arguments: [
    ("play Dancing Queen on YouTube", "dancing%20queen", 1),
    ("play a video about baking bread", "baking%20bread", 1),
    ("search youtube for cats and play the first one", "cats", 1),
    ("open youtube and search for cats and play the second video", "cats", 2),
])
func playsWithoutAI(phrase: String, words: String, number: Int) {
    #expect(parser.parse(phrase) == .local([.openURL("https://www.youtube.com/results?search_query=" + words), .openResult(number)]))
}

@Test func bookingAHotelOpensOneThenAsks() {
    #expect(parser.parse("book me a hotel room in Sweden") == .localThenAsk(
        [.openURL("https://www.booking.com/searchresults.html?ss=sweden&order=bayesian_review_score"), .openResult(1)],
        question: "Which dates, and how many people?"))
}

@Test("Details or a wish Nimble can't handle still go to the AI", arguments: ["book me a hotel in Rome for Friday", "book a quiet hotel in Rome"])
func detailsGoToAI(phrase: String) {
    #expect(parser.parse(phrase) == .headStart([.openURL("https://www.booking.com/searchresults.html?ss=rome")], phrase))
}

@Test func countsEachResultOnceAndSkipsEverythingElse() {
    let links = [nil, link("https://www.youtube.com/"), link("https://www.googleadservices.com/watch?v=ad"), link("https://www.youtube.com/watch?v=a"),
                 link("https://www.youtube.com/watch?v=a&t=9s"), link("https://www.youtube.com/watch?v=b")]
    #expect(ResultLinks.position(of: 1, among: links, on: videos) == 3)
    #expect(ResultLinks.position(of: 2, among: links, on: videos) == 5)
    #expect(ResultLinks.position(of: 3, among: links, on: videos) == nil)
}

@Test func neverPicksThePageItIsOn() {
    let page = URL(string: "https://www.youtube.com/watch?v=a")!
    #expect(ResultLinks.position(of: 1, among: [link("https://www.youtube.com/watch?v=a"), link("https://www.youtube.com/watch?v=b")], on: page) == 1)
}

@Test("Unknown sites and lookalikes are left alone", arguments: ["https://www.google.com/search?q=cats", "https://youtube.com.evil.example/results", "https://notyoutube.com/results"])
func leavesOtherSites(address: String) {
    #expect(ResultLinks.position(of: 1, among: [link("https://www.youtube.com/watch?v=a")], on: URL(string: address)!) == nil)
}

@Test func paidSpotsOnAmazonAreSkipped() {
    let page = URL(string: "https://www.amazon.co.uk/s?k=cable")!
    let links = [link("https://www.amazon.co.uk/sspa/click?url=%2Fdp%2FX"), link("https://www.amazon.co.uk/Cable/dp/B01")]
    #expect(ResultLinks.position(of: 1, among: links, on: page) == 1)
}

@Test func waitsForTheNewResultsNotTheOldOnes() {
    let wanted = URL(string: "https://www.booking.com/searchresults.html?ss=new%20york&order=price")!
    #expect(ResultLinks.isShowing(wanted, on: URL(string: "https://www.booking.com/searchresults.en-gb.html?lang=en&ss=New+York&order=price")!))
    #expect(!ResultLinks.isShowing(wanted, on: URL(string: "https://www.booking.com/searchresults.html?ss=rome&order=price")!))
    #expect(!ResultLinks.isShowing(wanted, on: videos))
}

@Test func halfASentenceNeverStartsMusic() { #expect(!parser.canRunImmediately("play")); #expect(parser.canRunImmediately("next song")) }

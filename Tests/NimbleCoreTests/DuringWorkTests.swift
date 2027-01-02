import Foundation
import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Notes", "Calendar", "Safari", "Spotify"])

@Test("A new request replaces the task", arguments: [
    ("open YouTube", "open YouTube"), ("Open up Gmail.", "Open up Gmail"), ("actually, open Notes", "open Notes"), ("no, open YouTube", "open YouTube"), ("stop, open YouTube", "open YouTube"),
    ("forget that, find me a flight to Paris", "find me a flight to Paris"), ("never mind, and open Gmail instead", "open Gmail instead"), ("switch task, play some jazz", "play some jazz"),
    ("search for cats", "search for cats"), ("find me a hotel in Rome", "find me a hotel in Rome"), ("book a table for two at Nobu", "book a table for two at Nobu"), ("what's the weather in Oslo", "what's the weather in Oslo"),
    ("email Anna that I'm running late", "email Anna that I'm running late"), ("translate good morning to French", "translate good morning to French"), ("go to Amazon", "go to Amazon"), ("quit Safari", "quit Safari"),
    ("I changed my mind, make it nicer", "make it nicer"), ("play Hey Jude on Spotify", "play Hey Jude on Spotify"), ("turn on night shift", "turn on night shift"),
])
func switches(said: String, next: String) { #expect(parser.duringWork(said) == .switchTo(next)) }

@Test("More about the same task", arguments: [
    "for 3 adults and 2 children, the kids are 7 and 10", "under 200 dollars", "with breakfast", "make it two people", "no, make it two people", "actually from March 3 to March 5", "the cheaper one", "and with a pool", "also open the reviews",
    "find a cheaper one", "book the double room", "click the blue one", "scroll down", "go back", "open the first one", "two people", "next Friday", "sort by price", "what about Paris", "how much is it", "show me the second one", "the kids are 7 and 10",
    "write it more politely", "email it to Anna", "add breakfast", "choose the second room", "yes", "and then open Gmail", "set the date to March 4", "not that one", "in Stockholm", "continue", "look at the other one", "stop at the second page",
])
func belongsToTheTask(said: String) { #expect(parser.duringWork(said) == .detail(said)) }

@Test("Only stops", arguments: ["stop", "Stop.", "cancel", "okay stop", "nimble stop", "no stop"])
func stops(said: String) { #expect(parser.duringWork(said) == .stop) }

@Test("Drops it and closes the page", arguments: ["forget it", "Never mind.", "close it", "close that", "cancel that", "no, forget that", "drop it", "close tab", "close this tab"])
func drops(said: String) { #expect(parser.duringWork(said) == .drop) }

@Test func droppingNothingIsNotARequest() {
    #expect(parser.afterDropping("forget it") == "" && parser.afterDropping("no, never mind") == "" && parser.afterDropping("drop that, open Gmail") == "open Gmail")
    #expect(parser.afterDropping("close it") == nil && parser.afterDropping("open YouTube") == nil && parser.afterDropping("forget me not flowers near me") == nil)
}

@Test func theVolumeDoesNotEndATask() {
    #expect(parser.duringWork("volume down") == .aside([.volume(.down)]))
    #expect(parser.duringWork("pause the music") == .aside([.media(.playPause)]))
}

@Test("Only the last wish counts", arguments: [
    ("open YouTube, actually open Wikipedia", "https://en.wikipedia.org"), ("Open YouTube. Actually, open Wikipedia.", "https://en.wikipedia.org"), ("actually open Wikipedia", "https://en.wikipedia.org"), ("Actually, open Wikipedia.", "https://en.wikipedia.org"),
    ("open YouTube no wait open Gmail", "https://mail.google.com/mail/u/0/"), ("open YouTube, I mean Netflix", "https://www.netflix.com"), ("open YouTube, no, Wikipedia", "https://en.wikipedia.org"), ("open Amazon, sorry, eBay", "https://www.ebay.com"),
    ("open YouTube, actually Gmail, no wait, Netflix", "https://www.netflix.com"), ("no, open Netflix", "https://www.netflix.com"), ("search YouTube for cats, never mind, open Reddit", "https://www.reddit.com"),
])
func changedTheirMind(said: String, address: String) { #expect(parser.parse(said) == .local([.openURL(address)])) }

@Test("Their own words are never cut", arguments: ["email Anna that I actually can't come", "type no wait for me", "email Sam sorry I'm late", "write actually I agree"])
func keepsTheWholeMessage(said: String) { #expect(parser.lastWish(in: said) == nil) }

@Test func addressesAreRecognized() {
    #expect(WebAddress.read("wikipedia.org") == "https://wikipedia.org" && WebAddress.read("https://a.com/b?c=d") == "https://a.com/b?c=d")
    #expect(WebAddress.read("cats and dogs") == nil && WebAddress.read("3.5") == nil && WebAddress.read("hi there.com") == nil)
}

@Test func everyKnownSiteIsAWholeAddress() {
    for site in Site.all + Site.more { #expect(WebAddress.read(site.home) != nil, "\(site.names)"); #expect(!site.names.isEmpty) }
    #expect(Site.more.count > 400)
}

private let evening = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 21))!
private func hour(_ request: QuickRequest?) -> (String, Int?, Int?)? {
    guard case .mac(.remind(let title, let date))? = request?.commands.first else { return nil }
    return (title, date.map { Calendar.current.component(.day, from: $0) }, date.map { Calendar.current.component(.hour, from: $0) })
}

@Test("Reminders and alarms", arguments: [
    ("remind me to buy milk", "Buy milk", nil, nil), ("remind me to call mom at 5", "Call mom", 2, 17), ("set an alarm for 7 am", "Alarm", 2, 7), ("wake me up at 7", "Alarm", 2, 7),
    ("remind me tomorrow to send the report", "Send the report", 2, 9), ("set a reminder for tomorrow at 9 to call the bank", "Call the bank", 2, 9), ("remind me in 20 minutes to check the oven", "Check the oven", 1, 21), ("add milk to my shopping list", "Milk", nil, nil),
] as [(String, String, Int?, Int?)])
func reminds(said: String, title: String, day: Int?, at: Int?) throws {
    let found = try #require(hour(QuickRequest.timing(said, now: evening)))
    #expect(found.0 == title && found.1 == day && found.2 == at, "\(found)")
}

@Test("The Mac does these itself", arguments: [
    ("set the volume to 50", .mac(.volume(50))), ("unmute", .mac(.unmute)), ("make the screen brighter", .mac(.brighter)), ("turn on dark mode", .mac(.darkMode(true))), ("turn off dark mode", .mac(.darkMode(false))), ("turn off the wifi", .mac(.wifi(false))),
    ("show desktop", .mac(.hideAll)), ("restart my computer", .mac(.power(.restart))), ("what time is it", .mac(.tell(.time))), ("how much battery do I have left", .mac(.tell(.battery))), ("set a timer for 10 minutes", .mac(.timer(seconds: 600))),
    ("timer 5 minutes", .mac(.timer(seconds: 300))), ("set timer for one and a half hours", .mac(.timer(seconds: 5400))), ("cancel the timer", .mac(.stopTimers)), ("close YouTube", .closeSite("youtube")), ("close the YouTube tab", .closeSite("youtube")),
    ("print this", .press(.init("p", [.command]))), ("go to the top", .scroll(.up, .end)), ("scroll down a bit", .scroll(.down, .small)), ("stop the music", .media(.playPause)), ("skip this song", .media(.next)),
] as [(String, Command)])
func doesItself(said: String, command: Command) { #expect(parser.parse(said) == .local([command])) }

@Test("These are about the page, so the AI looks", arguments: [
    "what does the first review say", "what are the reviews like", "find the login button", "is this a good price", "does this hotel have a pool", "summarize this page", "sort by price", "add two adults", "the first one", "open the door", "delete this email", "write a message to my landlord",
])
func looksAtThePage(said: String) { #expect(parser.parse(said) == .needsAI(said)) }

@Test func questionsDuringATaskStayWithTheTask() {
    for said in ["is there a pool", "does it have parking", "are pets allowed"] { #expect(parser.duringWork(said) == .detail(said)) }
}

@Test("Closing more than one", arguments: [
    ("close both tabs", [.closeOpened(2)]), ("close both", [.closeOpened(2)]), ("close both of them", [.closeOpened(2)]), ("close them both", [.closeOpened(2)]), ("close the two tabs", [.closeOpened(2)]), ("can you close both of those tabs", [.closeOpened(2)]), ("close both the tabs", [.closeOpened(2)]),
    ("close them", [.closeOpened(nil)]), ("close all of them", [.closeOpened(nil)]), ("close those tabs", [.closeOpened(nil)]), ("close YouTube and Wikipedia", [.closeSite("youtube"), .closeSite("wikipedia")]), ("close Wikipedia", [.closeSite("wikipedia")]),
] as [(String, [Command])])
func closesSeveral(said: String, commands: [Command]) { #expect(parser.parse(said) == .local(commands)) }

@Test func closingASiteDuringATaskStillClosesIt() {
    #expect(parser.duringWork("close Wikipedia") == .switchTo("close Wikipedia") && parser.duringWork("close both tabs") == .switchTo("close both tabs") && parser.duringWork("close it") == .drop)
}

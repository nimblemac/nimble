import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Safari", "Notes", "Google Chrome", "Maps", "Mail", "Spotify"])

@Test("Everyday requests never wait for an AI", arguments: [
    ("open YouTube", Command.openURL("https://www.youtube.com")),
    ("pull up the Netflix website", .openURL("https://www.netflix.com")),
    ("take me to gmail", .openURL("https://mail.google.com")),
    ("open google", .openURL("https://www.google.com")),
    ("open mail", .openApp("Mail")),
    ("open spotify", .openApp("Spotify")),
    ("open maps", .openApp("Maps")),
    ("search YouTube for cat videos", .openURL("https://www.youtube.com/results?search_query=cat%20videos")),
    ("open youtube and search for cat videos", .openURL("https://www.youtube.com/results?search_query=cat%20videos")),
    ("find a usb cable on Amazon", .openURL("https://www.amazon.com/s?k=usb%20cable")),
    ("search for salt & pepper on amazon", .openURL("https://www.amazon.com/s?k=salt%20%26%20pepper")),
    ("show me hotels in New York", .openURL("https://www.booking.com/searchresults.html?ss=new%20york")),
    ("find flights from Stockholm to Rome", .openURL("https://www.google.com/travel/flights?q=flights%20from%20stockholm%20to%20rome")),
    ("directions to Central Park", .openURL("https://www.google.com/maps/dir/?api=1&destination=central%20park")),
    ("find coffee near me", .openURL("https://www.google.com/maps/search/coffee%20near%20me")),
    ("what's the weather in Stockholm?", .searchWeb("what's the weather in stockholm")),
    ("how do I boil an egg", .searchWeb("how do i boil an egg")),
    ("look up the Eiffel Tower", .searchWeb("the eiffel tower")),
    ("check my email inbox", .openURL("https://mail.google.com/mail/u/0/")),
    ("check my emails", .openURL("https://mail.google.com/mail/u/0/")),
    ("open my drafts", .openURL("https://mail.google.com/mail/u/0/#drafts")),
    ("write an email", .openURL("https://mail.google.com/mail/u/0/?view=cm&fs=1&tf=1")),
    ("find the cheapest hotels in Rome", .openURL("https://www.booking.com/searchresults.html?ss=rome&order=price")),
    ("find the best pizza in Austin", .searchWeb("find the best pizza in austin")),
    ("what is the best laptop", .searchWeb("what is the best laptop")),
    ("open the first result", .openResult(1)),
    ("play the second video", .openResult(2)),
    ("click on the third link", .openResult(3)),
    ("next song", .media(.next)),
    ("pause the music", .media(.playPause)),
    ("open wifi settings", .openURL("x-apple.systempreferences:com.apple.wifi-settings-extension")),
    ("refresh the page", .press(.init("r", [.command]))),
])
func runsWithoutAI(phrase: String, expected: Command) { #expect(parser.parse(phrase) == .local([expected])) }

@Test("Bigger jobs open the right page at once, then the AI goes on", arguments: [
    ("find me a hotel in Austin for Thursday", "https://www.booking.com/searchresults.html?ss=austin"),
    ("book a flight to Rome", "https://www.google.com/travel/flights?q=flight%20to%20rome"),
    ("play the best cat video on YouTube", "https://www.youtube.com/results?search_query=best%20cat%20video"),
    ("send all my emails", "https://mail.google.com/mail/u/0/#drafts"),
    ("send an email to Sam saying I'm late", "https://mail.google.com/mail/u/0/?view=cm&fs=1&tf=1"),
    ("buy a usb cable on amazon", "https://www.amazon.com/s?k=usb%20cable"),
])
func startsAtOnce(phrase: String, address: String) { #expect(parser.parse(phrase) == .headStart([.openURL(address)], phrase)) }

@Test("Anything about the person, the screen or unclear still goes to the AI", arguments: [
    "find my order on amazon", "what is this", "where is the save button", "book a meeting room in the office", "order a pizza",
    "find a hotel", "find a hotel in", "play chess", "what's the cheapest one", "show me my hotels in rome",
    "who is that", "what's on my screen", "directions to my hotel", "open the first video on youtube", "how do i fix this",
])
func leavesTheRestToAI(phrase: String) { #expect(parser.parse(phrase) == .needsAI(phrase)) }

@Test func neverActsOnHalfASentence() {
    for phrase in ["save", "copy", "zoom in", "refresh"] { #expect(!parser.canRunImmediately(phrase)) }
}

@Test func anotherCommandAfterASearchStillRuns() {
    #expect(parser.parse("search youtube for cats and open mail")
        == .local([.openURL("https://www.youtube.com/results?search_query=cats"), .openApp("Mail")]))
}

@Test func claudeIsOnlyOfferedToTheDeveloper() {
    #expect(!AIProvider.keyChoices(isDeveloper: false).contains(.claude))
    #expect(AIProvider.keyChoices(isDeveloper: true).contains(.claude))
}

@Test func moneyAndMessagesAlwaysGetASecondLook() {
    for goal in ["book me a hotel", "send all my emails", "buy a cable on amazon", "delete the draft"] { #expect(RiskWords.needsProof(goal)) }
    #expect(!RiskWords.needsProof("play dancing queen on youtube"))
}

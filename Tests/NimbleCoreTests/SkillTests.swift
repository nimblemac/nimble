import Foundation
import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Safari", "Notes", "Google Chrome", "YouTube TV", "TV", "Calendar", "Spotify"])
private func opens(_ phrase: String) -> String? {
    switch parser.parse(phrase) {
    case .local(let commands), .localThenAsk(let commands, _): if case .openURL(let address)? = commands.first { address } else { nil }
    default: nil
    }
}

@Test("Every way of saying it opens YouTube at once", arguments: [
    "Open YouTube", "open up YouTube", "Open up YouTube.", "can you open up youtube for me please", "Nimble, open up YouTube", "open you tube", "I want to watch YouTube", "I want to go on YouTube",
    "open YouTube in a new tab", "open a new tab and go to YouTube", "go on youtube", "youtube", "could you pull up YouTube real quick", "take me to youtube.com", "let's go to YouTube", "load up youtube",
    "open the YouTube website", "I wanna go on YouTube", "start YouTube", "just open YouTube now", "would you open YouTube, please?", "log into YouTube", "hey nimble open up youtube", "put on YouTube",
])
func opensYouTube(phrase: String) { #expect(opens(phrase) == "https://www.youtube.com") }

@Test("Places inside a site", arguments: [
    ("open my YouTube history", "https://www.youtube.com/feed/history"), ("go to my subscriptions on YouTube", "https://www.youtube.com/feed/subscriptions"), ("show me my orders", "https://www.amazon.com/gp/css/order-history"),
    ("open my amazon cart", "https://www.amazon.com/gp/cart/view.html"), ("check my LinkedIn messages", "https://www.linkedin.com/messaging"), ("open Instagram messages", "https://www.instagram.com/direct/inbox/"),
    ("open my sent emails", "https://mail.google.com/mail/u/0/#sent"), ("show me unread emails", "https://mail.google.com/mail/u/0/#search/is%3Aunread"), ("open facebook marketplace", "https://www.facebook.com/marketplace"),
    ("find my order on amazon", "https://www.amazon.com/gp/css/order-history"), ("open my trips on airbnb", "https://www.airbnb.com/trips/v1"), ("open shared with me in google drive", "https://drive.google.com/drive/shared-with-me"),
])
func opensPlaces(phrase: String, address: String) { #expect(opens(phrase) == address) }

@Test("New things", arguments: [
    ("make a new google doc", "https://docs.google.com/document/create"), ("create a spreadsheet called budget 2027", "https://docs.google.com/spreadsheets/create?title=Budget%202027"), ("start a zoom meeting", "https://zoom.us/start/videomeeting"),
    ("start a video call", "https://meet.new"), ("open a new presentation", "https://docs.google.com/presentation/create"), ("new doc", "https://docs.google.com/document/create"),
])
func makesNew(phrase: String, address: String) { #expect(opens(phrase) == address) }

@Test("Finding and sorting", arguments: [
    ("find emails from Anna", "https://mail.google.com/mail/u/0/#search/from%3A%28anna%29"), ("find headphones under $50 on amazon", "https://www.amazon.com/s?k=headphones&high-price=50"),
    ("search amazon for the cheapest usb cable", "https://www.amazon.com/s?k=usb%20cable&s=price-asc-rank"), ("find running shoes under 100 dollars", "https://www.google.com/search?udm=28&q=running%20shoes%20under%20%24100"),
    ("directions from Austin to Dallas", "https://www.google.com/maps/dir/?api=1&origin=austin&destination=dallas"), ("translate good morning to Spanish", "https://translate.google.com/?sl=auto&tl=es&text=good%20morning"),
    ("play Dancing Queen", "https://www.youtube.com/results?search_query=dancing%20queen"), ("play some jazz", "https://www.youtube.com/results?search_query=jazz"), ("open youtube and play lofi", "https://www.youtube.com/results?search_query=lofi"),
    ("show me the news", "https://news.google.com"), ("find cat videos", "https://www.youtube.com/results?search_query=cat%20videos"), ("open up youtube and search for lofi", "https://www.youtube.com/results?search_query=lofi"),
])
func findsThings(phrase: String, address: String) { #expect(opens(phrase) == address) }

@Test func twoSitesInOneSentence() {
    #expect(parser.parse("open up YouTube and Instagram") == .local([.openURL("https://www.youtube.com"), .openURL("https://www.instagram.com")]))
    #expect(parser.parse("open the Patagonia website") == .local([.searchWeb("patagonia")])) // Unknown, so the results and not a guess.
}

@Test("Still needs to see the screen", arguments: ["play chess", "open the menu", "play this", "open the file", "summarize this page", "open settings for this document", "email him that I'm late", "x", "open it"])
func stillNeedsAI(phrase: String) { #expect(parser.parse(phrase) == .needsAI(phrase)) }

@Test("Emails are written, not clicked together", arguments: [
    ("email Anna that I'm running late", "Anna"), ("send an email to Sam saying I'm late", "Sam"), ("send Sam Smith an email about the meeting", "Sam Smith"), ("write an email to anna at gmail dot com saying hi there", "anna@gmail.com"),
])
func writesMail(phrase: String, to: String) { #expect(parser.parse(phrase) == .write(.init(to: to, request: phrase))) }

@Test func aMailOpensFilledIn() {
    let draft = MailRequest.draft(from: "```{\"subject\":\"Late\",\"body\":\"Hi Sam,\\nI'm late & sorry.\"}```"), mail = MailRequest(to: "sam@a.com", request: "")
    #expect(draft.map(mail.address) == "https://mail.google.com/mail/u/0/?view=cm&fs=1&tf=1&to=sam%40a%2Ecom&su=Late&body=Hi%20Sam%2C%0AI%27m%20late%20%26%20sorry%2E")
    #expect(MailRequest.draft(from: "{\"subject\":\"x\",\"body\":\" \"}") == nil)
}

@Test func onlyACertainAddressIsUsed() {
    #expect(MailAddress.found(for: "Anna", in: ["Account: milo@x.com", "Anna Berg (anna.berg@x.com)"]) == "anna.berg@x.com")
    #expect(MailAddress.found(for: "Anna", in: ["Anna Berg (ab@x.com)", "Anna Lind (al@x.com)"]) == nil)
    #expect(MailAddress.found(for: "Anna", in: ["Anna", "milo@x.com"]) == nil)
}

private let friday: Date = { var c = DateComponents(); (c.year, c.month, c.day, c.hour) = (2027, 1, 1, 20); return Calendar.current.date(from: c)! }()

@Test("Times as people say them", arguments: [
    ("lunch with anna tomorrow at 12:30", "Lunch with anna", "20270102T123000/20270102T133000"), ("meeting with sam on monday at 3", "Meeting with sam", "20270104T150000/20270104T160000"),
    ("dentist appointment march 9 at 9 a.m", "Dentist appointment", "20270309T090000/20270309T100000"), ("call with lisa tomorrow at 10 am for 30 minutes", "Call with lisa", "20270102T100000/20270102T103000"),
    ("birthday party on the 12th of june", "Birthday party", "20270612/20270613"),
])
func readsTimes(words: String, title: String, dates: String) { #expect(EventTime.read(words, now: friday) == EventTime(title: title, dates: dates)) }
@Test func noTimeIsNotGuessed() { #expect(EventTime.read("meeting with sam", now: friday) == nil) }

@Test func hotelsTakeDatesAndGuests() {
    #expect(Stay.read(" from march 3 to march 5 for two people", now: friday)?.query == "&checkin=2027-03-03&checkout=2027-03-05&group_adults=2&no_rooms=1")
    #expect(Stay.read(" on march 3 for 2 nights", now: friday)?.query == "&checkin=2027-03-03&checkout=2027-03-05")
    #expect(Stay.read(" near the beach from march 3 to march 5", now: friday) == nil)
    #expect(Stay.read(" for thursday", now: friday) == nil)
}

@Test func theMacsOwnAIReadsLessButKeepsWhatMatters() {
    let controls = (1...200).map { ScreenText.Control(role: "AXLink", label: "Link \($0)") } + [.init(role: "AXTextField", label: ""), .init(role: "AXButton", label: "Night Shift")]
    let text = ScreenText.describe(app: "A", today: "", controls: controls, texts: [], request: "turn on night shift", limit: .local)
    #expect(text.contains("201 TextField") && text.contains("202 Button Night Shift") && text.contains("\n1 Link") && !text.contains("150 Link") && text.contains("more controls"))
}

@Test func theAnswerFormatKeepsItsOrder() throws {
    let connection = AIConnection(provider: .nimble, base: URL(string: "http://127.0.0.1:5000/v1")!, model: "m")
    for (shape, first, last) in [(AIWire.Shape.plan, "\"say\":{", "\"actions\":{"), (.mail, "\"subject\":{", "\"body\":{")] {
        let body = try #require(AIWire.request(connection, secret: "", instructions: "", turns: [.person("hi", picture: nil)], shape: shape).httpBody), text = String(decoding: body, as: UTF8.self)
        _ = try JSONSerialization.jsonObject(with: body)
        #expect(try #require(text.range(of: first)).lowerBound < #require(text.range(of: last)).lowerBound && !text.contains("format-"))
    }
}

// MARK: Misheard words

@Test("Closes what was opened", arguments: ["close it", "Close it.", "close that", "can you close it please", "Nimble, close it", "close this", "okay close it now"])
func closesIt(phrase: String) { #expect(parser.parse(phrase) == .local([.closeLast])) }

@Test("Misheard, but clear", arguments: ["Closet", "closet.", "close eat", "clothes it", "close set", "closed it", "Clozit", "closet please"])
func closesItAnyway(phrase: String) { #expect(parser.parse(parser.understand(phrase)) == .local([.closeLast])) }

@Test("Names that were misheard", arguments: [("open you two", "https://www.youtube.com"), ("open yootube", "https://www.youtube.com"), ("oben netflicks", "https://www.netflix.com"), ("open instagran", "https://www.instagram.com")])
func opensAnyway(phrase: String, address: String) { #expect(opens(parser.understand(phrase)) == address) }

@Test func otherGuessesAreUsedFirst() {
    #expect(parser.understand("Blow set.", guesses: ["Blow that.", "Close that."]) == "Close that.")
    #expect(parser.understand("play this", guesses: ["play"]) == "play this") // Says less than what was heard.
    #expect(parser.understand("quite nodes", guesses: ["quit Notes"]) == "quite nodes") // Nothing is quit on a guess.
    #expect(opens(parser.understand("Go to my Mazon.", guesses: ["Go to Mazon.", "Go to Amazon."])) == "https://www.amazon.com")
    #expect(parser.understand("open YouTube", guesses: ["close it"]) == "open YouTube") // Already clear.
}

@Test("Requests for the AI are left alone", arguments: [
    "open the menu", "open the file", "open it", "play this", "play chess", "summarize this page", "click the blue one", "what does this say", "find my closet photos", "buy a closet", "close the popup",
    "close the menu", "open the closet", "make it nicer", "read this to me", "send it", "the second one", "two people", "next Friday", "open the first one", "open messages from Anna", "fill in this form", "sign me up", "book it", "delete it", "compare these", "answer him", "yes", "thank you", "open invoices", "open the document", "log out", "print it", "write it again", "open camera", "open doctor", "open folder", "open my bank", "closer", "clothes", "the closest one",
])
func leavesTheRestAlone(phrase: String) { #expect(parser.understand(phrase) == phrase) }

@Test func understandingTakesNoTime() {
    let phrases = ["closet", "open yootube", "compare these two phones", "play this"]
    for phrase in phrases { _ = parser.understand(phrase, guesses: phrases) }
    let time = ContinuousClock().measure { for _ in 0..<100 { for phrase in phrases { _ = parser.understand(phrase, guesses: phrases) } } } / 400
    print("UNDERSTAND average:", time)
    #expect(time < .milliseconds(10))
}

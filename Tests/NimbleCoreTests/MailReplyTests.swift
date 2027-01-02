import Foundation
import Testing
@testable import NimbleCore

private let parser = CommandParser(appNames: ["Notes", "Messages"])

@Test("Who a reply goes to", arguments: [
    ("respond to Jerry", .person("Jerry")), ("respond to Jerry saying thank you", .person("Jerry")), ("reply to Jerry and say Thursday works", .person("Jerry")), ("respond to Jerry thank you", .person("Jerry")),
    ("write back to Jerry Smith saying I'm on my way", .person("Jerry Smith")), ("reply to Jerry's email", .person("Jerry")), ("reply to the email from Jerry saying yes", .person("Jerry")), ("reply yes to Anna", .person("Anna")),
    ("open my email and respond to Jerry saying thanks", .person("Jerry")), ("email Jerry back saying thank you", .person("Jerry")), ("send Jerry a reply saying yes", .person("Jerry")), ("answer Jerry", .person("Jerry")),
    ("respond to him saying thank you", .open), ("reply to this email", .open), ("reply saying thank you", .open), ("respond", .open), ("reply to the last email", .latest),
] as [(String, MailReply.Target)])
func whoItGoesTo(said: String, target: MailReply.Target) {
    guard case .reply(let reply) = parser.parse(said) else { Issue.record("not a reply: \(said) \(parser.parse(said))"); return }
    #expect(reply.target == target && reply.request == said && reply.exact == nil)
}

@Test("Only these exact words", arguments: [("respond to Jerry and just say thank you", "Thank you."), ("reply to Jerry saying just thank you", "Thank you."), ("just reply to Jerry saying exactly See you on Friday", "See you on Friday."), ("reply just saying thanks", "Thanks.")])
func exactWords(said: String, text: String) {
    guard case .reply(let reply) = parser.parse(said) else { Issue.record("not a reply: \(said)"); return }
    #expect(reply.exact == text)
}

@Test("These are written nicely", arguments: ["respond to Jerry saying I just got home", "reply to Jerry saying just wanted to say hi"])
func notExact(said: String) {
    guard case .reply(let reply) = parser.parse(said) else { Issue.record("not a reply: \(said)"); return }
    #expect(reply.exact == nil)
}

@Test("Not an email", arguments: ["reply to the comment", "answer the question", "answer the phone", "reply to Anna on LinkedIn", "respond to the first comment"])
func notAReply(said: String) { if case .reply = parser.parse(said) { Issue.record("\(said)") } }

private typealias Item = GmailPage.Item
@Test func findsTheRightEmail() {
    let list = [Item("AXRow", "", 3), Item("AXStaticText", "Anna Berg", 5), Item("AXStaticText", "Jerry called", 5), Item("AXRow", "", 3), Item("AXStaticText", "Jerry Smith", 5), Item("AXStaticText", "Feedback", 5)]
    #expect(GmailPage.row(from: "Jerry", in: list) == 3 && GmailPage.row(from: nil, in: list) == 0 && GmailPage.row(from: "Tom", in: list) == nil && GmailPage.replyButton(in: list) == nil)
}

@Test func readsTheNewestMessage() {
    let mail = [Item("AXHeading", "Feedback"), Item("AXHeading", "Milo"), Item("AXButton", "Reply"), Item("AXHeading", "Jerry Smith"), Item("AXButton", "Reply"), Item("AXStaticText", "The list is attached."), Item("AXLink", "Reply"), Item("AXLink", "Forward")]
    #expect(GmailPage.replyButton(in: mail) == 6 && GmailPage.sender(in: mail) == "Jerry Smith" && GmailPage.text(in: mail) == "The list is attached.")
    #expect(GmailPage.isFrom("jerry", "Jerry Smith") && !GmailPage.isFrom("Jerry", "Jerryson Ltd"))
}

@Test func searchesInTheSameAccount() {
    let reply = MailReply(target: .person("Jerry"), request: "")
    #expect(reply.address(near: URL(string: "https://mail.google.com/mail/u/1/#inbox")).hasPrefix("https://mail.google.com/mail/u/1/#search/"))
    #expect(reply.address(near: nil).hasPrefix("https://mail.google.com/mail/u/0/#search/"))
}

@Test func neverAgreesToSomethingUnsaid() {
    let thanks = MailReply(target: .open, request: "respond to Jerry saying thank you")
    #expect(thanks.safe("Hi Jerry, thank you for the list. Thursday at 3 works perfectly for me. Let's connect then. I appreciate it. Best, Milo") == "Hi Jerry,\n\nThank you for the list. I appreciate it.")
    #expect(thanks.safe("Hi Jerry,\n\nThank you so much.\n\nKind regards,") == "Hi Jerry,\n\nThank you so much.")
    let yes = MailReply(target: .open, request: "tell him Thursday works")
    #expect(yes.safe("Hi Jerry, Thursday at 3 works well for me.") == "Hi Jerry,\n\nThursday at 3 works well for me.")
    #expect(MailReply.isEmpty("Hi Jerry,") && !MailReply.isEmpty("Hi Jerry,\n\nThank you so much."))
}

@Test func neverAnswersAMachineInSomeonesName() {
    let list = [Item("AXRow", "", 3), Item("AXCell", "", 4), Item("AXStaticText", "Jerry Smith (via Google Drive)", 6), Item("AXRow", "", 3), Item("AXCell", "", 4), Item("AXStaticText", "Supabase", 6), Item("AXStaticText", "me", 6), Item("AXStaticText", "Jerry", 6), Item("AXCell", "", 4), Item("AXStaticText", "Security", 6)]
    #expect(GmailPage.row(from: "Jerry", in: list) == 3 && GmailPage.row(from: "Security", in: list) == nil)
    let mine = [Item("AXHeading", "Subject"), Item("AXHeading", "Jerry Smith"), Item("AXHeading", "Milo"), Item("AXLink", "Reply")]
    #expect(GmailPage.sender(in: mine, looking: "Jerry") == "Jerry Smith" && GmailPage.sender(in: mine) == "Milo")
}

@Test func headingsInsideTheEmailAreNotTheSender() {
    let mail = [Item("AXHeading", "Inbox"), Item("AXHeading", "Feedback"), Item("AXHeading", "Jerry Smith"), Item("AXButton", "Reply"), Item("AXHeading", "What I noticed"), Item("AXStaticText", "Six things."), Item("AXLink", "Reply")]
    #expect(GmailPage.sender(in: mail) == "Jerry Smith" && GmailPage.sender(in: mail, looking: "Jerry") == "Jerry Smith" && GmailPage.text(in: mail) == "Six things.")
}

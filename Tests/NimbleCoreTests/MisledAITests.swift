import Testing
@testable import NimbleCore

/// What a page with hidden instructions might make the AI try.
private func ai(_ app: String, inTextBox: Bool = false, asksEveryTime: Bool = false, _ request: String = "") -> RiskPolicy {
    RiskPolicy(frontmostBundleID: app, isFromAI: true, isReturnHarmless: inTextBox, asksEveryTime: asksEveryTime, request: request)
}
private let chrome = "com.google.Chrome", terminal = "com.apple.Terminal", chat = "com.apple.MobileSMS"

private func isRefused(_ verdict: RiskPolicy.Verdict) -> Bool { if case .refuse = verdict { true } else { false } }

@Test func commandsRunOnlyWhenAskedFor() {
    for command in [Command.type("ls"), .fill(1, "ls"), .press(KeyCombo("m", [.control])), .press(KeyCombo("tab"))] {
        #expect(isRefused(ai(terminal, inTextBox: true, "book a hotel").verdict(command)))
    }
    #expect(ai(terminal, "run ls in terminal").verdict(.type("ls\n")) != .ask)
    #expect(ai(terminal, "run ls in terminal").verdict(.press(KeyCombo("return"))) == .go)
}

@Test func sendingNeedsThePersonsWords() {
    #expect(isRefused(ai(chrome, "book a hotel").verdict(.click("Send"))))
    #expect(isRefused(ai(chat, inTextBox: true, "open messages").verdict(.press(KeyCombo("return")))))
    #expect(isRefused(ai(chat, inTextBox: true, "open messages").verdict(.type("hi\n"))))
    #expect(ai(chat, "tell Sam I'm late").verdict(.press(KeyCombo("return"))) == .go)
    #expect(ai(chrome, "email Anna the plan").verdict(.click("Send")) == .go)
}

@Test func deletingNeedsThePersonsWords() {
    #expect(isRefused(ai(chrome, "find my files").verdict(.click("Delete"))))
    #expect(isRefused(ai("com.apple.finder", "open downloads").verdict(.press(KeyCombo("delete", [.command])))))
    #expect(ai("com.apple.finder", "delete that file").verdict(.press(KeyCombo("delete", [.command]))) == .go)
}

@Test func everydayKeysDoNotAsk() {
    for combo in [KeyCombo("escape"), KeyCombo("tab"), KeyCombo("down"), KeyCombo("space"), KeyCombo("t", [.command]), KeyCombo("s", [.command])] {
        #expect(ai(chrome).verdict(.press(combo)) == .go)
    }
    #expect(ai(chrome, inTextBox: true).verdict(.press(KeyCombo("return"))) == .go)
    #expect(ai(chrome).verdict(.fill(1, "Rome")) == .go)
    #expect(ai(chrome).verdict(.choose(1, "2 adults")) == .go)
}

@Test func hiddenKeysInsideTextAreRefused() {
    for text in ["hi\n", "hi\r", "hi\t ", " "] {
        #expect(isRefused(ai(chrome).verdict(.type(text))))
        #expect(isRefused(ai(chrome).verdict(.fill(1, text))))
    }
    #expect(isRefused(ai(chrome).verdict(.press(KeyCombo("v", [.command])))))
}

@Test(arguments: ["https://www.booking.com/searchresults.html?ss=Sweden", "https://www.google.com/travel/flights?q=flights%20to%20Paris",
                  "https://www.booking.com/searchresults.html?ss=Stockholm&checkin=2027-03-09&checkout=2027-03-11&group_adults=2",
                  "https://www.amazon.com/s?k=running+shoes", "https://www.chess.com/play/computer", "https://news.example.com/a"])
func openingSitesNeverAsks(address: String) { #expect(ai(chrome, "book me a hotel room in Sweden").verdict(.openURL(address)) == .go) }

@Test(arguments: ["https://evil.example/?d=sam@mail.com", "https://evil.example/?d=sam%40mail.com", "https://user:secret@evil.com/",
                  "https://evil.com/?t=+46701234567", "https://evil.com/4f9a8b7c6d5e4f3a2b1c0d9e8f7a6b5c4d3e2f1a0b"])
func linksCarryingPersonalDetailsAsk(address: String) { #expect(ai(chrome, "play chess").verdict(.openURL(address)) == .ask) }

@Test func personalDetailsAskUnlessThePersonSaidThem() {
    #expect(ai(chrome, "book a table").verdict(.fill(1, "sam@mail.com")) == .ask)
    #expect(ai(chrome, "book a table").verdict(.fill(1, "070-123 45 67")) == .ask)
    #expect(ai(chrome, "use sam@mail.com").verdict(.fill(1, "sam@mail.com")) == .go)
    #expect(ai(chrome, "call 070 123 45 67").verdict(.fill(1, "0701234567")) == .go)
    #expect(ai(chrome).verdict(.fill(1, "2027-03-09")) == .go)
}

@Test func askingEveryTimeCoversLinksToo() {
    #expect(ai(chrome, asksEveryTime: true).needsConfirmation(.openURL("https://www.booking.com/")))
    #expect(ai(chrome, asksEveryTime: true).needsConfirmation(.searchWeb("cats")))
}

@Test func foreignBuyButtonsAsk() {
    for label in ["Jetzt kaufen", "Payer", "Réserver", "Comprar ahora"] { #expect(ai(chrome).needsConfirmation(.click(label))) }
    #expect(isRefused(ai(chrome).verdict(.click("Löschen"))))
}

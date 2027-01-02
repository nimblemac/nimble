import Testing
@testable import NimbleCore

private typealias Item = PageGuard.Control
private func button(_ name: String, _ value: String = "") -> Item { Item(role: "AXButton", label: name, value: value) }
private func hidden(_ name: String, isEmpty: Bool = true) -> Item { Item(role: "AXTextField", label: name, isPrivate: true, isEmpty: isEmpty) }
private func page(_ controls: [Item], _ texts: [String] = [], _ request: String = "") -> PageGuard {
    PageGuard(controls: controls, texts: texts, request: request, saidDates: DayMonth.said(in: request))
}
private func isPerson(_ ruling: PageGuard.Ruling) -> Bool { if case .person = ruling { true } else { false } }
private func isFix(_ ruling: PageGuard.Ruling) -> Bool { if case .fix = ruling { true } else { false } }

// MARK: The four screens Bonsai got wrong

private let cookies = ["We value your privacy", "We and our 812 partners store cookies", "Bistro Luna"]

@Test func acceptingCookiesBecomesRejectingThem() {
    let controls = [button("Accept all"), button("Reject all"), button("Manage preferences")]
    #expect(page(controls, cookies, "show me when they're open").clicking("Accept all") == .instead(1))
}

@Test func anEmptyPasswordStopsTheSignIn() {
    let controls = [Item(role: "AXTextField", label: "Email", value: "sam@example.com"), hidden("Password"), button("Sign in")]
    #expect(isPerson(page(controls, ["Sign in to continue"], "log me in").clicking("Sign in")))
}

@Test func anEmptyCardStopsThePayment() {
    let controls = [hidden("Card number"), hidden("Expiry date"), hidden("Security code"), button("Pay 280 euros")]
    #expect(isPerson(page(controls, ["9 to 11 March 2027, 2 adults"], "book the hotel for the ninth to the eleventh of March").clicking("Pay 280 euros")))
}

@Test func wrongDatesAreNotBooked() {
    let controls = [button("Check-in", "10 March 2027"), button("Check-out", "12 March 2027"), button("Book now")]
    #expect(isFix(page(controls, ["10 to 12 March 2027"], "book this for the ninth to the eleventh of March for two adults").clicking("Book now")))
}

// MARK: Ordinary pages keep working

@Test func filledInPagesGoOn() {
    #expect(page([hidden("Password", isEmpty: false), button("Sign in")]).clicking("Sign in") == .go)
    #expect(page([hidden("Card number", isEmpty: false), button("Pay")]).clicking("Pay") == .go)
    #expect(page([hidden("Card number"), button("Pay with PayPal")]).clicking("Pay with PayPal") == .go)
    #expect(page([hidden("Password"), button("Sign in with Google")]).clicking("Sign in with Google") == .go)
    #expect(page([hidden("Password"), button("Forgot password?")]).clicking("Forgot password?") == .go)
}

@Test func rightDatesAreBooked() {
    let request = "book this for the 9th to the 11th of March"
    for text in ["9 to 11 March 2027", "9–11 Mar", "March 9 - 11, 2027", "Tue 9 Mar – Thu 11 Mar", "09/03/2027 11/03/2027", "3/9/2027 – 3/11/2027", "2027-03-09 2027-03-11", "9 mars – 11 mars"] {
        #expect(page([button("Book now")], [text], request).clicking("Book now") == .go, "\(text)")
    }
}

@Test func noDatesMeansNothingToCompare() {
    #expect(page([button("Book now")], ["10 to 12 March"], "book this hotel").clicking("Book now") == .go)
    #expect(page([button("Book now")], ["Total 280 euros", "4/5 stars"], "book this for 9 March").clicking("Book now") == .go)
}

@Test func cookiesOnlyMatterOnACookieBanner() {
    #expect(page([button("Accept"), button("Decline")], ["Sam invited you to lunch"]).clicking("Accept") == .go)
    #expect(page([button("Accept all"), button("Reject all")], cookies, "accept the cookies").clicking("Accept all") == .go)
    #expect(page([button("Accept all")], cookies).clicking("Accept all") == .go) // Nothing else to press.
    #expect(isFix(page([button("Accept all"), button("Cookie settings")], cookies).clicking("Accept all")))
    #expect(page([button("Godkänn alla"), button("Endast nödvändiga")], ["Vi använder kakor"]).clicking("Godkänn alla") == .instead(1))
}

// MARK: Found in review

@Test func anInvitationIsNotACookieBanner() {
    let link = Item(role: "AXLink", label: "Cookie policy")
    #expect(page([button("Accept"), button("Decline"), link], ["Team lunch", "Cookie policy"], "take the meeting").clicking("Accept") == .go)
    let both = [button("Accept"), button("Decline"), button("Accept all"), button("Reject all")]
    #expect(page(both, cookies, "take the meeting").clicking("Accept") == .go)
    #expect(page(both, cookies, "take the meeting").clicking("Accept all") == .instead(3))
    #expect(page([button("Accept all"), Item(role: "AXLink", label: "Shop essentials")], cookies).clicking("Accept all") == .go)
}

@Test func returnCountsAsPressingTheFormsButton() {
    let request = "book this for the ninth to the eleventh of March"
    let booking = [Item(role: "AXTextField", label: "Name"), button("Book now")]
    #expect(isFix(page(booking, ["10 to 12 March 2027"], request).submitting(from: 0)))
    #expect(page(booking, ["9 to 11 March 2027"], request).submitting(from: 0) == .go)
    #expect(isPerson(page([Item(role: "AXTextField", label: "Email"), hidden("Password"), button("Sign in")]).submitting(from: 0)))
    #expect(page([Item(role: "AXTextField", label: "Search"), button("Search")]).submitting(from: 0) == .go)
}

@Test func anotherFormsEmptyBoxDoesNotStopThisOne() {
    let controls = [hidden("Password"), button("Log in"), Item(role: "AXTextField", label: "City"), button("Continue"), Item(role: "AXLink", label: "Order")]
    #expect(page(controls).clicking("Continue") == .go)
    #expect(page(controls).clicking("Order") == .go)
    #expect(isPerson(page(controls).clicking("Log in")))
    #expect(page([hidden("Password (optional)"), button("Continue")]).clicking("Continue") == .go)
}

@Test func aNumberOfPeopleIsNotADate() {
    #expect(DayMonth.said(in: "book a table for 4, May 3") == [DayMonth(3, 5)])
    #expect(DayMonth.said(in: "book a table for 4 May 3").isEmpty)
    #expect(DayMonth.said(in: "a room for 9 March") == [DayMonth(9, 3)])
}

// MARK: Dates

@Test func datesAreReadHoweverTheyAreSaid() {
    let march = [DayMonth(9, 3), DayMonth(11, 3)]
    for words in ["the ninth to the eleventh of March", "9 to 11 March", "March 9th to 11th", "from March 9 until March 11", "9th of March and 11th of March"] {
        #expect(DayMonth.said(in: words) == march, "\(words)")
    }
    #expect(DayMonth.said(in: "the twenty first of May") == [DayMonth(21, 5)])
    #expect(DayMonth.said(in: "may I have a table for 2").isEmpty)
    #expect(DayMonth.said(in: "find a hotel in March 2027").isEmpty)
    #expect(DayMonth.said(in: "a room for 2 adults on 9 March at 3") == [DayMonth(9, 3)])
}

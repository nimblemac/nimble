import Testing
@testable import NimbleCore

private let ai = RiskPolicy(frontmostBundleID: "com.google.Chrome", isFromAI: true)

@Test(arguments: ["increase adults Adults 2", "Checkout date", "Search hotels", "Lägg till barn", "Continue", "10", "Sort order by price"])
func harmlessStepsDoNotAsk(label: String) { #expect(!ai.needsConfirmation(.click(label))) }

@Test(arguments: ["Book now", "Reserve", "Complete booking", "Pay 320 €", "Boka", "Slutför bokning", "Reservera"])
func payingAndBookingAsk(label: String) { #expect(ai.needsConfirmation(.click(label))) }

@Test func aYesNeverCarriesOverToPaying() {
    #expect(ai.mustAskEveryTime(.click("Pay 320 €")))
    #expect(ai.mustAskEveryTime(.click("Complete booking")))
    #expect(!ai.mustAskEveryTime(.click("Reserve")))
}

@Test(arguments: ["Accept cookies", "Confirm my choices", "Agree", "Submit", "Remove filter", "Order history", "Settings", "Next"])
func everydayButtonsJustWork(label: String) { #expect(ai.verdict(.click(label)) == .go) }

@Test func linksAndTickBoxesDoNotPay() {
    let link = RiskPolicy(frontmostBundleID: nil, isFromAI: true, control: .link)
    #expect(link.verdict(.click("Book Hotel Norr")) == .go)
    #expect(link.verdict(.click("How to pay less for hotels in Sweden")) == .go)
    #expect(link.needsConfirmation(.click("Pay now")))
    #expect(RiskPolicy(frontmostBundleID: nil, isFromAI: true, control: .choice).verdict(.click("Pay at the property")) == .go)
}

@Test func decodesFormActionsAndReason() throws {
    let plan = try AIPlan.decode(#"{"say":"Setting guests","why":"The page shows 2 adults.","done":false,"actions":[{"do":"click","id":3,"text":"add adult"},{"do":"choose","id":4,"text":"7"},{"do":"fill","id":5,"text":"Rome"}]}"#)
    #expect(plan.why == "The page shows 2 adults.")
    #expect(plan.commands == [.clickNumber(3, "add adult"), .choose(4, "7"), .fill(5, "Rome")])
}

@Test(arguments: [("Yeah.", Reply.yes), ("yes book it", .yes), ("Sure", .yes), ("okay", .yes), ("nope", .no), ("No, stop", .no),
                  ("for 3 adults and 2 children", .change("for 3 adults and 2 children")),
                  ("yes but make it two rooms", .change("yes but make it two rooms")), ("um", .unclear)])
func understandsAnswers(speech: String, expected: Reply) { #expect(Reply(speech) == expected) }

@Test(arguments: ["Card number", "CVC", "Kortnummer", "Password", "Security code"])
func privateFieldsAreLeftToThePerson(label: String) { #expect(PrivateFields.contains(label)) }
@Test func ordinaryFieldsAreFine() { #expect(!PrivateFields.contains("Discard draft")); #expect(!PrivateFields.contains("Destination")) }

import Foundation
import Testing
@testable import NimbleCore

// MARK: Dates nobody said

private func invented(_ text: String, _ request: String, screen: [String] = [], earlier: [DayMonth] = []) -> String? {
    MadeUpDate.found(in: text, request: request, said: earlier + DayMonth.said(in: request), screen: screen)
}

@Test func aDateNobodySaidIsCaught() {
    #expect(invented("hotels in Rome December 31 2026", "book me a hotel in Rome") == "31 December")
    #expect(invented("https://hotels.example/search?city=Rome&checkin=2027-03-09", "find a hotel in Rome") != nil)
}

@Test func aDateThePersonMeantIsFine() {
    #expect(invented("hotels in Rome 9 March", "a hotel in Rome on the ninth of March") == nil)
    #expect(invented("14/01/2027", "add dentist on the fourteenth of January") == nil)
    #expect(invented("2 January 2027", "what's on at the cinema tomorrow") == nil)
    #expect(invented("8 January", "find a table for next Friday") == nil)
    #expect(invented("hotels in Rome 9 March", "find a cheaper one with a pool", earlier: [DayMonth(9, 3)]) == nil)
}

@Test func aDateOnTheScreenMayBeCopied() {
    #expect(invented("Party 12 June", "put the party in my calendar", screen: ["Summer party, 12 June 2027"]) == nil)
}

@Test func textWithoutDatesIsFine() {
    #expect(invented("cheap flights to Barcelona", "find me a cheap flight to Barcelona") == nil)
    #expect(invented("running 10 minutes late", "write that I'm running ten minutes late") == nil)
}

// MARK: Long pages

@Test func aLongPageIsCutForTheAIOnThisMac() {
    let texts = (0..<2000).map { "Line number \($0) of a very long page" }
    let whole = ScreenText.describe(app: "Safari", today: "", controls: [], texts: texts)
    let cut = ScreenText.describe(app: "Safari", today: "", controls: [], texts: texts, limit: .local)
    #expect(whole.count > 60_000)
    #expect(cut.count < 5200 && cut.contains("Line number 0 of") && cut.contains("There is more text"))
    #expect(ScreenText.describe(app: "Safari", today: "", controls: [], texts: ["Short"], limit: .local).hasSuffix("Short"))
}

// MARK: A forgotten name

private func box(_ name: String, _ value: String = "") -> ScreenText.Control { .init(role: "AXTextField", label: name, value: value) }

@Test func anEmptyTitleIsPointedOut() {
    #expect(ForgottenName.hint(in: [box("Title"), box("Start date", "14/01/2027"), box("Location", "Dentist")])?.contains("“Title”") == true)
    #expect(ForgottenName.hint(in: [box("To:", "sam@example.com"), box("Subject:"), box("Message body", "Hi")])?.contains("“Subject:”") == true)
}

@Test func aFilledOrMissingTitleNeedsNoHint() {
    #expect(ForgottenName.hint(in: [box("Title", "Dentist"), box("Location")]) == nil)
    #expect(ForgottenName.hint(in: [box("Search"), box("City", "Rome")]) == nil)
    #expect(ForgottenName.hint(in: [.init(role: "AXStaticText", label: "Title")]) == nil)
}

@Test func aTurnKnowsWhetherItHasAPicture() {
    #expect(AITurn.person("hi", picture: Data()).hasPicture)
    #expect(!AITurn.person("hi", picture: nil).hasPicture && !AITurn.ai("ok").hasPicture)
}

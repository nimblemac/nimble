import Testing
@testable import NimbleCore

@Test func decodesPictureActions() throws {
    let plan = try AIPlan.decode(#"{"say":"Moving","done":false,"look":true,"actions":[{"do":"click_at","x":500,"y":250,"text":"white pawn"},{"do":"drag","x":1,"y":2,"x2":3,"y2":4,"text":"pawn"},{"do":"wait"}]}"#)
    #expect(plan.wantsPicture)
    #expect(plan.commands == [.clickAt(500, 250, "white pawn"), .drag(from: .init(1, 2), to: .init(3, 4), "pawn"), .wait])
}
@Test func rejectsPointsOutsideTheWindow() {
    #expect(throws: AIPlan.Invalid.self) { try AIPlan.decode(#"{"say":"","done":true,"actions":[{"do":"click_at","x":1500,"y":2,"text":"a"}]}"#) }
}
@Test(arguments: ["Köp nu", "Betala", "Boka", "Bekräfta", "Uppgradera"])
func swedishPayButtonsAsk(label: String) {
    #expect(RiskPolicy(frontmostBundleID: nil).needsConfirmation(.click(label)))
}
@Test func pictureClicksAreCheckedByDescription() {
    let ai = RiskPolicy(frontmostBundleID: nil, isFromAI: true)
    #expect(ai.needsConfirmation(.clickAt(1, 1, "Buy button")))
    #expect(!ai.needsConfirmation(.clickAt(1, 1, "white pawn")))
    #expect(ai.verdict(.clickAt(1, 1, "")) != .go)
}
@Test func searchingDoesNotNeedConfirmation() {
    let ai = RiskPolicy(frontmostBundleID: "com.google.Chrome", isFromAI: true, isReturnHarmless: true)
    #expect(!ai.needsConfirmation(.press(.init("return"))))
}

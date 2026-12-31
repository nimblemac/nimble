import Foundation
import Testing
@testable import NimbleCore

private let bigScreen = String(repeating: "12 Button Book now for two nights\n", count: 200)

@Test func onlyTheNewestScreenIsSent() {
    var memory = AIMemory()
    for step in 1...10 { memory = memory.adding("step \(step)", answer: "{}") }
    let sent = memory.asking("now", screen: bigScreen, picture: Data([1])).asOneMessage
    #expect(sent.text.count < bigScreen.count + 400)
    #expect(sent.text.contains("step 10") && sent.picture == Data([1]))
    #expect(memory.turns.count == 6)
}

@Test func memoryAlwaysStartsWithThePerson() {
    var memory = AIMemory()
    for step in 1...9 { memory = memory.adding("\(step)", answer: "{}") }
    guard case .person = memory.turns.first else { Issue.record("starts with the AI"); return }
}

@Test func screenKeepsRealNumbersWhileLeavingOutEmptyControls() {
    let text = ScreenText.describe(app: "Chrome", today: "Monday", controls: [
        .init(role: "AXGroup", label: ""), .init(role: "AXButton", label: "Book"), .init(role: "AXTextField", label: ""),
        .init(role: "AXButton", label: "", near: "Adults 2"),
    ], texts: ["Book", "280 euros", "280 euros"])
    #expect(!text.contains("1 Group"))
    #expect(text.contains("2 Button Book\n3 TextField (no name)\n4 Button (no name, next to: Adults 2)"))
    #expect(text.hasSuffix("Text:\n280 euros"))
}

@Test func developerCodeForgivesTypingStyleOnly() {
    let print = DeveloperCode.fingerprint("ABCD-EFGH")
    #expect(DeveloperCode.isRight(" abcd efgh ", for: print))
    #expect(!DeveloperCode.isRight("ABCD-EFGX", for: print))
    #expect(!DeveloperCode.isRight("", for: "") && !DeveloperCode.isRight("", for: nil))
}

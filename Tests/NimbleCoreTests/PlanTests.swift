import Testing
@testable import NimbleCore

@Test func decodesAPlanEvenInsideACodeFence() throws {
    let reply = """
    ```json
    {"say":"Opening Mail","done":false,"actions":[{"do":"open_app","text":"Mail"},{"do":"click","id":4},
    {"do":"press","text":"n","modifiers":["command"]},{"do":"scroll","text":"down"}]}
    ```
    """
    let plan = try AIPlan.decode(reply)
    #expect(plan.say == "Opening Mail")
    #expect(!plan.isDone)
    #expect(plan.commands == [.openApp("Mail"), .clickNumber(4), .press(.init("n", [.command])), .scroll(.down, .page)])
}

@Test(arguments: ["not json", #"{"say":"x","done":true,"actions":[{"do":"run_shell","text":"ls"}]}"#,
                  #"{"say":"x","done":true,"actions":[{"do":"open_url","text":"file:///etc/passwd"}]}"#])
func rejectsAnythingUnexpected(reply: String) {
    #expect(throws: AIPlan.Invalid.self) { try AIPlan.decode(reply) }
}

@Test func theAINeedsAReasonWhereThePersonDoesNot() {
    let user = RiskPolicy(frontmostBundleID: "com.apple.Safari")
    let ai = RiskPolicy(frontmostBundleID: "com.apple.Safari", isFromAI: true)
    for command in [Command.press(.init("return")), .press(.init("return", [.command])), .type("hello\n"), .click("Send"), .click("")] {
        #expect(user.verdict(command) == .go)
        #expect(ai.verdict(command) != .go)
        #expect(!ai.needsConfirmation(command)) // Refused, not asked about.
    }
}

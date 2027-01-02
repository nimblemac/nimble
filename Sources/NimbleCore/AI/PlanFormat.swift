import Foundation

/// The exact shape of an answer. Nimble's own AI can't write anything else, so its answers are always readable.
/// Written out by hand because the order matters: the AI writes in this order, and it does better when it says what it is doing before it picks an action.
enum PlanFormat {
    private static let modifiers = Modifier.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
    private static let text = #"{"type":"string"}"#, number = #"{"type":"integer"}"#, yesNo = #"{"type":"boolean"}"#

    static let plan: String = {
        let actions = [
            action(["click"], [("id", number), ("text", text)], needs: ["id"]),
            action(["fill", "choose"], [("id", number), ("text", text)], needs: ["id", "text"]),
            action(["open_app", "open_url", "search_web", "type"], [("text", text)], needs: ["text"]),
            action(["press"], [("text", text), ("modifiers", #"{"type":"array","items":{"enum":[\#(modifiers)]}}"#)], needs: ["text"]),
            action(["scroll"], [("text", #"{"enum":["up","down","left","right"]}"#)], needs: ["text"]),
            action(["wait"], [], needs: []),
            action(["click_at"], [("x", number), ("y", number), ("text", text)], needs: ["x", "y"]),
            action(["drag"], [("x", number), ("y", number), ("x2", number), ("y2", number), ("text", text)], needs: ["x", "y", "x2", "y2"]),
        ].joined(separator: ",")
        return object([("say", text), ("why", text), ("memo", text), ("needs_you", yesNo), ("done", yesNo), ("look", yesNo),
                       ("actions", #"{"type":"array","maxItems":10,"items":{"anyOf":[\#(actions)]}}"#)],
                      needs: ["say", "needs_you", "done", "actions"]) // Every word it writes takes time, so the rest only when it matters.
    }()

    static let mail = object([("subject", text), ("body", text)], needs: ["subject", "body"])

    private static func action(_ names: [String], _ parts: [(String, String)], needs: [String]) -> String {
        object([("do", #"{"enum":[\#(list(names))]}"#)] + parts, needs: ["do"] + needs)
    }
    private static func object(_ parts: [(String, String)], needs: [String]) -> String {
        #"{"type":"object","additionalProperties":false,"required":[\#(list(needs))],"properties":{\#(parts.map { "\"\($0.0)\":\($0.1)" }.joined(separator: ","))}}"#
    }
    private static func list(_ names: [String]) -> String { names.map { "\"\($0)\"" }.joined(separator: ",") }
}

import Foundation

/// Describes the screen in as few words as possible. Numbers always match the real controls, even when some are left out.
public enum ScreenText {
    public struct Control: Sendable {
        let role: String, label: String, near: String, value: String
        public init(role: String, label: String, near: String = "", value: String = "") {
            self.role = role; self.label = label; self.near = near; self.value = value
        }
    }

    private static let maxControls = 120
    private static let maxTextLength = 100
    /// Worth listing even without a name, because the AI may need to fill them.
    private static let fields: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXPopUpButton"]

    public static func describe(app: String, today: String, controls: [Control], texts: [String]) -> String {
        let lines = controls.enumerated().compactMap { index, item in line(index + 1, item) }.prefix(maxControls)
        var seen = Set(controls.map { short($0.label, maxTextLength) })
        let words = texts.map { short($0, maxTextLength) }.filter { !$0.isEmpty && seen.insert($0).inserted }
        return "Today: \(today)\nFront app: \(app)\nControls:\n\(lines.joined(separator: "\n"))\nText:\n\(words.joined(separator: "\n"))"
    }

    private static func line(_ number: Int, _ item: Control) -> String? {
        guard !(item.label.isEmpty && item.near.isEmpty && item.value.isEmpty) || fields.contains(item.role) else { return nil }
        let name = item.label.isEmpty ? (item.near.isEmpty ? "(no name)" : "(no name, next to: \(short(item.near, 60)))") : short(item.label, 70)
        return "\(number) \(item.role.dropFirst(2)) \(name)\(item.value.isEmpty ? "" : " = \(short(item.value, 40))")"
    }

    private static func short(_ text: String, _ length: Int) -> String { String(text.prefix(length)).replacing("\n", with: " ") }
}

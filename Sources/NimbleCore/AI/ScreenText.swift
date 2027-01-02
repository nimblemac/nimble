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

    /// How much of the screen to send. Reading is what takes the AI on this Mac the longest.
    public struct Limit: Sendable {
        let controls: Int, letters: Int
        public static let local = Limit(controls: 45, letters: 1500)
    }

    public static func describe(app: String, today: String, controls: [Control], texts: [String], request: String = "", limit: Limit? = nil) -> String {
        let wanted = words(request), named = controls.enumerated().compactMap { index, item in line(index + 1, item).map { (text: $0, item: item) } }
        let lines = limit.map { closest(named, wanted, $0.controls) } ?? named.prefix(maxControls).map(\.text)
        var seen = Set(controls.map { short($0.label, maxTextLength) })
        let rest = texts.map { short($0, maxTextLength) }.filter { !$0.isEmpty && seen.insert($0).inserted }
        return "Today: \(today)\nFront app: \(app)\nControls:\n\(lines.joined(separator: "\n"))\nText:\n\(fitting(rest, limit?.letters).joined(separator: "\n"))"
    }

    private static func words(_ text: String) -> Set<String> { Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 2 }.map(String.init)) }

    /// Boxes to fill and anything the request mentions always stay. The rest goes in from the top until it is full.
    private static func closest(_ all: [(text: String, item: Control)], _ wanted: Set<String>, _ limit: Int) -> [String] {
        guard all.count > limit else { return all.map(\.text) }
        func matters(_ item: Control) -> Bool { fields.contains(item.role) || !words(item.label + " " + item.near).isDisjoint(with: wanted) }
        let first = all.indices.filter { matters(all[$0].item) }.prefix(limit), chosen = Set(first)
        let kept = chosen.union(all.indices.filter { !chosen.contains($0) }.prefix(limit - first.count))
        return kept.sorted().map { all[$0].text } + ["(\(all.count - kept.count) more controls are not listed. Scroll to see others.)"]
    }

    private static func fitting(_ words: [String], _ limit: Int?) -> [String] {
        guard let limit else { return words }
        var left = limit
        let kept = words.prefix { left -= $0.count + 1; return left >= 0 }
        return kept.count == words.count ? words : kept + ["(There is more text. Scroll to read it.)"]
    }

    private static func line(_ number: Int, _ item: Control) -> String? {
        guard !(item.label.isEmpty && item.near.isEmpty && item.value.isEmpty) || fields.contains(item.role) else { return nil }
        let name = item.label.isEmpty ? (item.near.isEmpty ? "(no name)" : "(no name, next to: \(short(item.near, 60)))") : short(item.label, 70)
        return "\(number) \(item.role.dropFirst(2)) \(name)\(item.value.isEmpty ? "" : " = \(short(item.value, 40))")"
    }

    private static func short(_ text: String, _ length: Int) -> String { String(text.prefix(length)).replacing("\n", with: " ") }
}

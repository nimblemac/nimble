import Foundation

public enum WebAddress {
    /// A whole address, also when "https://" was left out. Nil for anything with other words in it.
    public static func read(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.wholeMatch(of: /(?i)(https?:\/\/)?([a-z0-9-]+\.)+[a-z]{2,}(:\d+)?([\/?#]\S*)?/) != nil else { return nil }
        return text.lowercased().hasPrefix("http") && text.contains("://") ? text : "https://" + text
    }

    /// A website known by name, for when the AI asks for an app that isn't there.
    public static func named(_ name: String) -> String? { Site.named(name.lowercased())?.home }
}

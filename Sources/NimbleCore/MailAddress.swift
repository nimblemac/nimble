import Foundation

/// Finds who an email will go to, so the question before sending always names the real address.
public enum MailAddress {
    /// The one address that is shown together with this name. Nil when there is none, or more than one.
    public static func found(for name: String, in texts: [String]) -> String? {
        let words = name.lowercased().split(separator: " ").map(String.init)
        let matches = texts.flatMap { text -> [String] in
            let lower = text.lowercased()
            return lower.matches(of: /[a-z0-9._%+-]+@[a-z0-9-]+(?:\.[a-z0-9-]+)+/).map { String($0.output) }
                .filter { address in words.allSatisfy { lower.replacing(address, with: "").contains($0) } || words.allSatisfy { address.contains($0) } }
        }
        let all = Set(matches)
        return all.count == 1 ? all.first : nil
    }
}

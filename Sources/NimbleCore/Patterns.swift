import Foundation

/// Preparing a pattern takes far longer than using it, so each one is prepared once. Sentences are checked many times while someone talks.
enum Patterns {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: NSRegularExpression] = [:]
    /// Patterns with someone's own words in them are rare, but must not pile up.
    private static let most = 1500

    static func ready(_ pattern: String) -> NSRegularExpression? {
        lock.withLock {
            if let regex = known[pattern] { return regex }
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            if known.count >= most { known = [:] }
            known[pattern] = regex
            return regex
        }
    }
}

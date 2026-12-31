import Foundation

/// The small file on the website that says which version is newest.
public struct Release: Decodable, Equatable, Sendable {
    public let version: String
    public init(version: String) { self.version = version }

    /// Numbers and dots only, because it comes from the internet and is shown on screen.
    public var isWellFormed: Bool { version.wholeMatch(of: /[0-9]{1,4}(\.[0-9]{1,4}){1,3}/) != nil }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        candidate.compare(current, options: .numeric) == .orderedDescending
    }
}

import Foundation

/// Everything Nimble knows about someone, in a file they can open and read. Keys and passwords are never in it.
public struct DataCopy: Encodable, Sendable {
    public let email: String
    public let plan: Subscription?
    public let settings: [String: String]
    public let aiRepliesThisMonth: Int
    public let aiTokensThisMonth: Int
    public let savedAt: Date

    public init(email: String, plan: Subscription?, settings: [String: String], aiRepliesThisMonth: Int, aiTokensThisMonth: Int, savedAt: Date) {
        self.email = email; self.plan = plan; self.settings = settings
        self.aiRepliesThisMonth = aiRepliesThisMonth; self.aiTokensThisMonth = aiTokensThisMonth; self.savedAt = savedAt
    }

    public func file() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }
}

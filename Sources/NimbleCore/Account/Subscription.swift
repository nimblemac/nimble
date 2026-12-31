import Foundation

/// The plan as our server last reported it.
public struct Subscription: Codable, Equatable, Sendable {
    public let status: String
    public let trialEnd: Date?
    public let periodEnd: Date?
    public let isEnding: Bool
    public let interval: String?
    public var offer: PlanOffer { PlanOffer(interval: interval) }
    /// Someone else at their company pays.
    public var isMember: Bool { interval == "member" }
    /// Someone gave it to them. It ends by itself, and nobody pays.
    public var isGift: Bool { interval == "gift" }
    /// Their company has a team plan, but all its places are taken.
    public var isTeamFull: Bool { status == "team_full" }

    public init(status: String, trialEnd: Date?, periodEnd: Date?, isEnding: Bool, interval: String? = nil) {
        self.status = status; self.trialEnd = trialEnd; self.periodEnd = periodEnd; self.isEnding = isEnding; self.interval = interval
    }

    /// An empty list means they have never started a plan.
    public static func decode(_ data: Data) throws -> Subscription? {
        struct Row: Decodable { let status: String?; let trial_end: String?; let current_period_end: String?; let cancel_at_period_end: Bool?; let billing_interval: String? }
        guard let row = try JSONDecoder().decode([Row].self, from: data).first, let status = row.status else { return nil }
        return Subscription(status: status, trialEnd: date(row.trial_end), periodEnd: date(row.current_period_end),
                            isEnding: row.cancel_at_period_end ?? false, interval: row.billing_interval)
    }

    private static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        return (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }
}

/// Decides whether Nimble may work right now.
public enum Access: Equatable, Sendable {
    case trial(daysLeft: Int), paid, free, paymentFailed, none, ended, unchecked

    /// Being offline for a few days must not lock out someone who has paid.
    static let offlineGrace: TimeInterval = 3 * 86_400

    public var isAllowed: Bool {
        switch self {
        case .trial, .paid, .free, .paymentFailed: true
        case .none, .ended, .unchecked: false
        }
    }

    public static func decide(_ plan: Subscription?, checked: Date?, now: Date) -> Access {
        guard let checked, now.timeIntervalSince(checked) < offlineGrace, checked.timeIntervalSince(now) < 3600 else { return .unchecked }
        guard let plan else { return .none }
        switch plan.status {
        case "trialing":
            let left = plan.trialEnd?.timeIntervalSince(now) ?? 0
            // Payment news can be a little late, but an old trial can't run on forever.
            if left < -offlineGrace { return .unchecked }
            return .trial(daysLeft: max(0, Int((left / 86_400).rounded(.up))))
        case "active": return .paid
        case "free": return .free
        case "past_due": return .paymentFailed
        case "incomplete", "team_full": return .none
        default: return .ended
        }
    }
}

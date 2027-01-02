/// The ways to pay. The server holds the real prices; these must match them.
/// Companies agree on theirs in a meeting, so the app never names a team price.
public enum PlanOffer: String, CaseIterable, Codable, Sendable {
    case yearly, monthly, team

    /// The two for one person, shown side by side.
    public static let personal: [PlanOffer] = [.yearly, .monthly]

    public var title: String {
        switch self {
        case .yearly: "Yearly"
        case .monthly: "Monthly"
        case .team: "Nimble for your company"
        }
    }
    /// What it comes to per month, so they are easy to compare.
    public var perMonth: String {
        switch self {
        case .yearly: "$8 a month"
        case .monthly: "$12 a month"
        case .team: "Book a meeting"
        }
    }
    /// Only the number, for the big price.
    public var amount: String { String(perMonth.prefix { $0 != " " }) }
    public var charged: String {
        switch self {
        case .yearly: "$96 once a year"
        case .monthly: "$12 every month"
        case .team: "We agree on a price that fits your team"
        }
    }
    public var price: String {
        switch self {
        case .yearly: "$96 a year"
        case .monthly: perMonth
        case .team: "the price you agreed on"
        }
    }
    /// $96 instead of 12 x $12.
    public var badge: String? { self == .yearly ? "Save 33%" : nil }

    /// Plans from before yearly existed have no interval, and those are all monthly.
    public init(interval: String?) {
        switch interval {
        case "year": self = .yearly
        case "team": self = .team
        default: self = .monthly
        }
    }
}

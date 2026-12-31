/// The order of getting started: feel it work first, then save an account, then the rest, one thing per screen.
public enum SetupStep: Equatable, Sendable {
    case welcome, goal, microphone, practice, signUp, control, pictures, plan, connect, ready, done

    public struct Facts: Sendable {
        public var hasGoal = false, hasTried = false, hasAccount = false, hasPlan = false, hasAI = false, hasFinished = false
        public var canHear = false, canClick = false, canSee = false
        public init() {}
    }

    /// Works from facts alone, so quitting halfway always comes back to the right screen.
    public static func next(_ facts: Facts) -> SetupStep {
        if !facts.hasAccount && !facts.hasTried {
            if !facts.hasGoal { return .welcome }
            return facts.canHear ? .practice : .microphone
        }
        if !facts.hasAccount { return .signUp }
        if !facts.canHear { return .microphone }
        if !facts.canClick { return .control }
        if !facts.canSee { return .pictures }
        if !facts.hasPlan { return .plan }
        if !facts.hasAI { return .connect }
        return facts.hasFinished ? .done : .ready
    }

    /// How far along the line at the top is. Nil hides it.
    public var progress: Double? {
        let order: [SetupStep] = [.goal, .microphone, .practice, .signUp, .control, .pictures, .plan, .connect, .ready]
        return order.firstIndex(of: self).map { Double($0 + 1) / Double(order.count) }
    }
}

/// What someone wants help with first. It only picks which examples they see, and stays on this Mac.
public enum Goal: String, CaseIterable, Sendable {
    case everyday, booking, messages, fun

    public var title: String {
        switch self {
        case .everyday: "Everyday Mac things"
        case .booking: "Booking and shopping"
        case .messages: "Messages and email"
        case .fun: "Something fun"
        }
    }
    public var examples: [String] {
        switch self {
        case .everyday: ["Open Notes", "Move this to the left", "Turn the volume down"]
        case .booking: ["Find me a hotel in Rome", "Find running shoes under $100", "Find a table for two tonight"]
        case .messages: ["Tell Sam I’m running late", "Write an email to my landlord", "Open my last email"]
        case .fun: ["Play chess against a bot", "Put on some jazz", "Find a film for tonight"]
        }
    }
}

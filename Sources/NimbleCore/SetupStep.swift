/// The order of getting started: see it work once, a few quick questions, an account, the AI's download, then 10 free commands. The plan comes after those.
public enum SetupStep: Equatable, Sendable {
    case welcome, goal, source, work, textSize, signUp, microphone, practice, control, startUp, plan, connect, pictures, ready, done

    public struct Facts: Sendable {
        public var hasStarted = false, hasGoal = false, hasSource = false, hasWork = false, hasTextSize = false, hasTried = false, hasUsedFree = false, hasStartUp = false
        public var hasAccount = false, hasPlan = false, hasAI = false, hasFinished = false
        /// They started the download, connected another AI or said "not now". Before there is a plan, that is enough.
        public var hasAnsweredAI = false
        /// They had an account on this Mac before, so they only logged out.
        public var knowsNimble = false
        public var canHear = false, canClick = false, canSee = false
        public init() {}
    }

    /// Works from facts alone, so quitting halfway always comes back to the right screen.
    public static func next(_ facts: Facts) -> SetupStep {
        facts.hasAccount ? afterAccount(facts) : beforeAccount(facts)
    }

    private static func beforeAccount(_ facts: Facts) -> SetupStep {
        if facts.hasFinished || facts.knowsNimble { return .signUp }
        if !facts.hasStarted { return .welcome }
        if !facts.hasTried { return facts.canHear ? .practice : .microphone }
        if !facts.hasGoal { return .goal }
        if !facts.hasSource { return .source }
        if !facts.hasWork { return .work }
        return facts.hasTextSize ? .signUp : .textSize
    }

    private static func afterAccount(_ facts: Facts) -> SetupStep {
        if !facts.canHear { return .microphone }
        if !facts.hasTried && !facts.hasPlan { return .practice }
        if !facts.canClick { return .control }
        if !facts.hasStartUp && !facts.hasFinished { return .startUp }
        if !facts.hasPlan && !facts.hasAI && !facts.hasAnsweredAI && !facts.hasFinished { return .connect } // It can arrive while they try the free commands.
        if !facts.hasPlan { return facts.hasUsedFree ? .plan : .done } // Home first. The card only after the free commands.
        if !facts.hasAI { return .connect }
        if !facts.canSee { return .pictures } // Only the AI ever needs pictures.
        return facts.hasFinished ? .done : .ready
    }

    /// The line at the top fills up twice: once on the way to the free commands, once after the plan has started.
    private static let toHome: [SetupStep] = [.microphone, .practice, .goal, .source, .work, .textSize, .signUp, .control, .startUp, .connect]
    private static let afterPlan: [SetupStep] = [.pictures, .ready]

    /// How far along the line at the top is. Nil hides it. Getting here already counts as the first part.
    public var progress: Double? {
        for part in [Self.toHome, Self.afterPlan] {
            if let place = part.firstIndex(of: self) { return Double(place + 2) / Double(part.count + 1) }
        }
        return nil
    }
}

/// What someone wants help with first. It picks which examples they see, and is saved with the account.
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

extension Goal {
    /// The first things to say at home. All of them work without an AI.
    public var tries: [String] {
        switch self {
        case .everyday: ["What’s the weather tomorrow?", "Turn the volume down", "Open my downloads"]
        case .booking: ["Find hotels in Rome", "Directions to the airport", "What’s the weather tomorrow?"]
        case .messages: ["Check my email", "Write an email", "Open my drafts"]
        case .fun: ["Search YouTube for jazz", "Pause the music", "Open YouTube"]
        }
    }
    /// A new one after each command that worked.
    public func suggestion(after done: Int) -> String { tries[max(done, 0) % tries.count] }
}

/// Where they heard about Nimble. Saved with the account when they make one, and never needed.
public enum HeardFrom: String, CaseIterable, Codable, Sendable {
    case tiktok, friend, search, video, other

    public var title: String {
        switch self {
        case .tiktok: "TikTok"
        case .friend: "Friends or family"
        case .search: "Google or another search"
        case .video: "YouTube or Instagram"
        case .other: "Somewhere else"
        }
    }
}

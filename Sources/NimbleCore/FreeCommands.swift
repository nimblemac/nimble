/// The commands everyone gets with an account, before a card or an AI. Only ones that worked are counted.
public struct FreeCommands: Equatable, Sendable {
    public static let limit = 10
    public let used: Int
    public init(used: Int) { self.used = min(max(used, 0), Self.limit) }
    public var left: Int { Self.limit - used }
    public var isFinished: Bool { left == 0 }
    public func afterOne() -> FreeCommands { FreeCommands(used: used + 1) }
}

/// Things to say. The tests check each one, so the app never promises "no AI" for something that needs it.
public enum Ideas {
    public struct Group: Identifiable, Sendable {
        public let title: String, icon: String, phrases: [String]
        public var id: String { title }
    }
    public static let instant = [
        Group(title: "Open things", icon: "square.grid.2x2", phrases: ["Open Notes", "Open YouTube", "Open my downloads"]),
        Group(title: "Look things up", icon: "magnifyingglass", phrases: ["What’s the weather tomorrow?", "Find hotels in Rome", "Directions to the airport"]),
        Group(title: "Email", icon: "envelope", phrases: ["Check my email", "Write an email", "Open my drafts"]),
        Group(title: "Music and sound", icon: "speaker.wave.2", phrases: ["Turn the volume down", "Pause the music", "Search YouTube for jazz"]),
        Group(title: "Windows and pages", icon: "macwindow", phrases: ["Move this to the left", "Scroll down", "Undo that"]),
    ]
    /// What someone gets from connecting an AI, each with something to say.
    public static let withAI = [
        Group(title: "Writes for you", icon: "pencil.line", phrases: ["Reply to Sam’s last email"]),
        Group(title: "Fills in forms", icon: "list.bullet.rectangle", phrases: ["Fill in this form for me"]),
        Group(title: "Helps you choose", icon: "arrow.left.arrow.right", phrases: ["Compare these two phones"]),
        Group(title: "Finds the right one", icon: "magnifyingglass", phrases: ["Find running shoes under $100"]),
    ]
    public static let needsAI = withAI.flatMap(\.phrases)
    public static let whenAI = "Nimble only asks your AI when it has to read the screen, choose, or write for you."
}

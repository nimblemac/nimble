import Foundation

/// Things the Mac itself can do at once, without clicking through any menu.
public enum MacAction: Equatable, Sendable {
    public enum Fact: Sendable { case time, day, battery, storage }
    public enum Power: String, Sendable { case restart = "Restart", shutDown = "Shut Down", logOut = "Log Out"; public static let all: [Power] = [.restart, .shutDown, .logOut] }

    case volume(Int), unmute
    case brighter, darker
    case darkMode(Bool)
    case wifi(Bool)
    case hideAll
    case sleep
    /// macOS asks by itself before anything closes.
    case power(Power)
    /// The browser the person uses comes to the front, so a shortcut lands there.
    case browser
    case tell(Fact)
    case say(String)
    case timer(seconds: Int), stopTimers
    case remind(String, at: Date?)
}

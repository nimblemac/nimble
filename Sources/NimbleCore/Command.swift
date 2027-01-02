public enum Direction: String, Sendable, Codable { case up, down, left, right }
public enum ScrollAmount: String, Sendable, Codable { case small, page, end }
public enum WindowPlacement: String, Sendable, Codable { case left, right, full, center, minimize }
public enum VolumeChange: String, Sendable, Codable { case up, down, mute }
public enum MediaChange: String, Sendable, Codable { case playPause, next, previous }
public enum Modifier: String, Sendable, Codable, CaseIterable { case command, shift, option, control }

public struct KeyCombo: Equatable, Sendable {
    public let key: String
    public let modifiers: Set<Modifier>
    public init(_ key: String, _ modifiers: Set<Modifier> = []) {
        self.key = key
        self.modifiers = modifiers
    }
}

/// A place in the window picture, from 0 to 1000 across and down.
public struct Spot: Equatable, Sendable {
    public let x: Int
    public let y: Int
    public init(_ x: Int, _ y: Int) { self.x = x; self.y = y }
}

/// One action Nimble can carry out on the Mac.
public enum Command: Equatable, Sendable {
    case openApp(String), quitApp(String)
    case openURL(String), searchWeb(String)
    case click(String), clickNumber(Int, String = ""), showNumbers
    case fill(Int, String), choose(Int, String)
    case clickAt(Int, Int, String), drag(from: Spot, to: Spot, String), wait
    case type(String), press(KeyCombo)
    case scroll(Direction, ScrollAmount)
    case placeWindow(WindowPlacement)
    case volume(VolumeChange), media(MediaChange)
    /// The first, second or later result on the page, such as a video or a hotel.
    case openResult(Int)
    /// Takes back what Nimble did for the request before this one.
    case undoLast
    /// Closes the page or app Nimble opened last.
    case closeLast
    /// Closes the newest few that Nimble opened, such as "close both tabs". Nil means every one.
    case closeOpened(Int?)
    /// Closes the tab of one website, such as "close YouTube".
    case closeSite(String)
    case stop
    case mac(MacAction)

    /// Succeeds visibly or fails with an error, so it needs no second look.
    public var isSelfEvident: Bool {
        switch self {
        case .openApp, .quitApp, .openURL, .searchWeb, .placeWindow, .volume, .media, .openResult, .scroll, .undoLast, .closeLast, .closeOpened, .closeSite, .mac: true
        default: false
        }
    }
}

public enum ParseResult: Equatable, Sendable {
    case empty
    case local([Command])
    /// These are all Nimble can do before the person answers the question.
    case localThenAsk([Command], question: String)
    /// These run at once, then the AI goes on with the whole request.
    case headStart([Command], String)
    case needsAI(String)
    /// The AI writes the text, and Nimble does the rest.
    case write(MailRequest)
    case reply(MailReply)

    public var asksAI: Bool {
        switch self {
        case .headStart, .needsAI, .write, .reply: true
        case .empty, .local, .localThenAsk: false
        }
    }

    /// How long to wait for more words before acting. Nil means at once.
    public var patience: Duration? {
        switch self {
        case .empty, .local: nil
        case .headStart, .localThenAsk: .milliseconds(250)
        case .needsAI, .write, .reply: .milliseconds(600)
        }
    }
}

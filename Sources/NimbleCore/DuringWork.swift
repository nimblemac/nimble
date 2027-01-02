import Foundation

/// What words said during a task mean for that task.
public enum DuringWork: Equatable, Sendable {
    /// Stop, and leave the page as it is.
    case stop
    /// Stop, and close what the task had opened.
    case drop
    /// Drop it, and do this instead.
    case switchTo(String)
    /// Something quick, such as the volume, that the task doesn't notice.
    case aside([Command])
    /// More about the task itself.
    case detail(String)
}

extension CommandParser {
    /// Nobody says these about the task they still want.
    private static let dropping = [
        "forget about that", "forget about it", "forget that", "forget it", "forget this", "never mind that", "never mind", "nevermind", "scratch that", "drop that", "drop it", "skip that", "leave that", "leave it",
        "stop doing that", "stop that", "cancel that", "i changed my mind", "changed my mind", "new task", "different task", "switch task", "switch tasks", "switch the task", "change task", "change of plans", "do something else",
    ]
    /// These can also begin a correction, such as "no, make it two people".
    private static let hesitating = ["nimble", "hey", "oh", "okay", "ok", "no", "wait", "hold on", "actually", "stop", "cancel", "instead", "sorry", "please", "now", "just", "um", "uh", "so", "can you", "could you", "i want you to"]
    private static let joining = ["and ", "also ", "then ", "but ", "with ", "without ", "for ", "plus ", "or ", "make it ", "make sure "]
    /// Words that point at the page or at what was found, so they belong to the task.
    private static let pointing: Set<String> = ["it", "its", "it's", "that", "this", "them", "these", "those", "one", "ones", "there", "here", "cheaper", "closer", "better", "other", "another", "more", "less", "instead"]
    private static let starting: Set<String> = ["find", "search", "look", "play", "watch", "listen", "email", "message", "text", "call", "remind", "translate", "order", "buy", "summarize", "read", "what", "what's", "who", "who's", "how"]
    /// With these, "a table" is something new and "the table" is on the page.
    private static let startingNew: Set<String> = ["open", "go", "show", "book", "reserve", "check", "get", "make", "create", "send", "start", "set", "turn", "schedule", "plan"]
    private static let fresh: Set<String> = ["a", "an", "me", "my", "to", "new", "up", "on", "off"]

    public func duringWork(_ speech: String) -> DuringWork {
        let said = speech.replacing("’", with: "'").trimmingCharacters(in: Self.edges)
        if let rest = Self.after(Self.dropping, in: said) {
            let next = Self.withoutHesitation(rest, also: ["and", "then"])
            return next.isEmpty ? .drop : .switchTo(next)
        }
        let bare = Self.withoutHesitation(said)
        if Self.after(Self.dropping, in: bare) != nil { return duringWork(bare) }
        if bare.isEmpty { return ["stop", "cancel"].contains { said.lowercased().contains($0) } ? .stop : .detail(speech) }
        guard !Self.joining.contains(where: bare.lowercased().hasPrefix) else { return .detail(speech) }
        switch parse(bare) {
        case .empty: return .detail(speech)
        case .local(let commands): return kind(of: commands, bare, speech)
        case .write: return Self.words(bare).dropFirst().first.map(Self.pointing.contains) == true ? .detail(speech) : .switchTo(bare)
        case .reply(let reply): return reply.target == .open ? .detail(speech) : .switchTo(bare)
        case .localThenAsk, .headStart: return Self.isAboutTask(bare) ? .detail(speech) : .switchTo(bare)
        case .needsAI: return Self.isNewRequest(bare) ? .switchTo(bare) : .detail(speech)
        }
    }

    /// "Forget that, open Gmail" when no task is running: what is left to do, or nothing at all. Nil when they said something else.
    public func afterDropping(_ speech: String) -> String? {
        let said = speech.replacing("’", with: "'").trimmingCharacters(in: Self.edges)
        guard Self.after(Self.dropping, in: said) != nil || Self.after(Self.dropping, in: Self.withoutHesitation(said)) != nil else { return nil }
        switch duringWork(speech) {
        case .drop: return ""
        case .switchTo(let next): return next
        default: return nil
        }
    }

    private func kind(of commands: [Command], _ bare: String, _ speech: String) -> DuringWork {
        if commands == [.stop] { return .stop }
        switch commands.first {
        case .closeSite, .closeOpened: return .switchTo(bare) // Ends the task, and still closes what they named.
        default: break
        }
        if commands == [.closeLast] || commands == [.press(KeyCombo("w", [.command]))] { return .drop }
        let isAside = commands.allSatisfy { if case .volume = $0 { true } else if case .media = $0 { true } else if case .mac = $0 { true } else { false } }
        if isAside { return .aside(commands) }
        let opens = commands.contains {
            switch $0 { case .openApp, .quitApp, .openURL, .searchWeb: true; default: false }
        }
        // "Is there a pool?" is about the page, even though it could be searched for.
        if opens, commands.allSatisfy({ if case .searchWeb = $0 { true } else { false } }), !Self.starting.union(["google", "when"]).contains(Self.words(bare).first ?? "") { return .detail(speech) }
        return opens ? .switchTo(bare) : .detail(speech)
    }

    private static func isAboutTask(_ text: String) -> Bool { !pointing.isDisjoint(with: words(text)) }

    /// A whole request of its own, not a word about the page.
    static func isNewRequest(_ text: String) -> Bool {
        let words = words(text)
        guard words.count >= 2, !isAboutTask(text) else { return false }
        if starting.contains(words[0]) { return words[1] != "about" }
        return startingNew.contains(words[0]) && fresh.contains(words[1]) && !words.dropFirst(2).contains("the")
    }

    private static func words(_ text: String) -> [String] { normalize(text).split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init) }

    private static func withoutHesitation(_ text: String, also more: [String] = []) -> String {
        var rest = text
        while let next = after(hesitating + more, in: rest) {
            // "Cancel my subscription" is a request, "cancel, open Gmail" isn't.
            let first = rest.lowercased()
            if first.hasPrefix("cancel ") || first.hasPrefix("stop "), ["my ", "the ", "a "].contains(where: next.lowercased().hasPrefix) { break }
            rest = next
        }
        return rest
    }

    /// What follows one of these, when it is there as whole words.
    private static func after(_ starts: [String], in text: String) -> String? {
        let lower = text.lowercased()
        guard let start = starts.filter({ lower.hasPrefix($0) && (lower.count == $0.count || !(lower.dropFirst($0.count).first?.isLetter ?? false) && lower.dropFirst($0.count).first != "'") }).max(by: { $0.count < $1.count }) else { return nil }
        return String(text.dropFirst(start.count)).trimmingCharacters(in: edges.union(.init(charactersIn: ";:-")))
    }
}

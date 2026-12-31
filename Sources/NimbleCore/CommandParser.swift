import Foundation

/// Turns speech into commands on-device. Anything it is not sure about goes to the AI.
public struct CommandParser: Sendable {
    private let appNames: [String]
    private static let edges = CharacterSet.whitespacesAndNewlines.union(.init(charactersIn: ".,!?"))

    public init(appNames: [String]) { self.appNames = appNames }

    public func parse(_ speech: String) -> ParseResult {
        let request = Self.stripFillers(speech.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !Self.normalize(request).isEmpty else { return .empty }
        if let commands = sequence(request) { return .local(commands) }
        if let quick = QuickRequest.read(Self.normalize(request)) { 
            if let question = quick.question { return .localThenAsk(quick.commands, question: question) }
            return .headStart(quick.commands, speech)
        }
        return .needsAI(speech)
    }

    /// True when more words could not change the meaning in a harmful way.
    public func canRunImmediately(_ partial: String) -> Bool {
        let phrase = Self.normalize(Self.stripFillers(partial))
        guard Phrasebook.fixed[phrase] != nil, !Phrasebook.oftenContinued.contains(phrase) else { return false }
        return !Phrasebook.fixed.keys.contains { $0.hasPrefix(phrase + " ") }
    }

    private func sequence(_ text: String) -> [Command]? {
        if let command = single(text) { return [command] }
        if let quick = QuickRequest.read(Self.corrected(Self.normalize(text))), quick.isWhole, quick.commands.count > 1 { return quick.commands }
        for joiner in [" and then ", " then ", " and "] {
            var start = text.startIndex
            while let range = text.range(of: joiner, options: .caseInsensitive, range: start..<text.endIndex) {
                if let head = single(String(text[..<range.lowerBound])),
                   let tail = sequence(String(text[range.upperBound...])) { return [head] + tail }
                start = range.upperBound
            }
        }
        return nil
    }

    private func single(_ text: String) -> Command? {
        if let mail = QuickRequest.mail(Self.normalize(text)), exactApp(afterOpening(Self.normalize(text))) == nil { return mail.isWhole ? mail.commands.first : nil }
        if let words = Self.remainder(of: text, after: ["type ", "write "]) { return .type(words) }
        let phrase = Self.corrected(Self.normalize(text.replacing(". ", with: " ")))
        if let command = Phrasebook.fixed[phrase] { return command }
        if ["check my calendar", "show my calendar", "open my calendar", "what's on my calendar"].contains(phrase), let app = exactApp("calendar") { return .openApp(app) }
        if ["check my messages", "open my messages", "show my messages"].contains(phrase), let app = exactApp("messages") { return .openApp(app) }
        if let named = exactApp(afterOpening(phrase)) { return .openApp(named) }
        if let quick = QuickRequest.read(phrase), quick.isWhole, quick.commands.count == 1, !hasFollowingCommand(Self.withoutSiteOpening(phrase)) { return quick.commands.first }
        if let query = Self.remainder(of: phrase, after: ["search the web for ", "look up ", "search for ", "google "]) {
            return hasFollowingCommand(query) ? nil : .searchWeb(query)
        }
        if let name = Self.remainder(of: phrase, after: ["quit ", "close "]) { return app(name).map(Command.quitApp) }
        if let name = Self.remainder(of: phrase, after: Self.opening) {
            return (Site.named(name)?.home ?? MacPlaces.address(name)).map(Command.openURL) ?? app(name).map(Command.openApp) ?? Self.url(name).map(Command.openURL)
        }
        if let target = Self.remainder(of: phrase, after: ["click on ", "click ", "tap ", "select "]) { return click(target) }
        if let keys = Self.remainder(of: phrase, after: ["press ", "hit "]) { return Self.combo(keys).map(Command.press) }
        return nil
    }

    private static let opening = ["open ", "launch ", "switch to ", "go to ", "start ", "pull up ", "bring up ", "take me to ", "visit ", "show me "]

    /// What follows "open", or nothing when the phrase starts another way.
    private func afterOpening(_ phrase: String) -> String { Self.remainder(of: phrase, after: Self.opening) ?? "" }

    /// "Open YouTube and search for cats" is one request, so its own "and" doesn't count as a second command.
    private static func withoutSiteOpening(_ phrase: String) -> String {
        guard remainder(of: phrase, after: opening) != nil, let joiner = phrase.range(of: " and ") else { return phrase }
        return String(phrase[joiner.upperBound...])
    }

    /// True for "cats and open mail", false for "cats and dogs".
    private func hasFollowingCommand(_ query: String) -> Bool {
        query.ranges(of: " and ").contains { sequence(String(query[$0.upperBound...])) != nil }
    }

    private func click(_ target: String) -> Command? {
        let number = Self.remainder(of: target, after: ["number "]) ?? target
        if let value = Int(number) ?? Phrasebook.numbers[number] { return .clickNumber(value) }
        let isLong = target.split(separator: " ").count > 5
        return isLong || target.contains(" and ") ? nil : .click(target)
    }

    private static func appName(_ spoken: String) -> String {
        let wanted = remainder(of: spoken, after: ["the "]) ?? spoken
        return wanted.hasSuffix(" app") ? String(wanted.dropLast(4)) : wanted
    }

    private func exactApp(_ spoken: String) -> String? {
        let name = Self.appName(spoken)
        return appNames.first { $0.lowercased() == name }
    }

    private func app(_ spoken: String) -> String? {
        if let exact = exactApp(spoken) { return exact }
        let name = Self.appName(spoken)
        let partial = appNames.filter { $0.lowercased().split(separator: " ").contains(Substring(name)) }
        return partial.count == 1 ? partial[0] : nil
    }

    private static func url(_ text: String) -> String? {
        let host = text.replacingOccurrences(of: " dot ", with: ".")
        guard host.wholeMatch(of: /[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}(\/\S*)?/) != nil else { return nil }
        return "https://" + host
    }

    private static func combo(_ text: String) -> KeyCombo? {
        let words = text.split(separator: " ").map(String.init)
        guard let last = words.last else { return nil }
        let modifiers = words.dropLast().compactMap { Phrasebook.modifiers[$0] }
        guard modifiers.count == words.count - 1 else { return nil }
        guard let key = Phrasebook.keys[last] ?? (last.count == 1 ? last : nil) else { return nil }
        return KeyCombo(key, Set(modifiers))
    }

    private static func corrected(_ phrase: String) -> String {
        guard let slip = Phrasebook.mishearings.first(where: { phrase.hasPrefix($0.key) }) else { return phrase }
        return slip.value + phrase.dropFirst(slip.key.count)
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: edges)
    }

    private static func stripFillers(_ text: String) -> String {
        guard let filler = Phrasebook.fillers.first(where: { text.lowercased().hasPrefix($0) }) else { return text }
        return stripFillers(String(text.dropFirst(filler.count)))
    }

    private static func remainder(of text: String, after prefixes: [String]) -> String? {
        guard let prefix = prefixes.first(where: { text.lowercased().hasPrefix($0) }) else { return nil }
        let rest = String(text.dropFirst(prefix.count))
        return rest.isEmpty ? nil : rest
    }
}

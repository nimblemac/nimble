import Foundation

/// Turns speech into commands on-device. Anything it is not sure about goes to the AI.
public struct CommandParser: Sendable {
    private let appNames: [String]
    let appKeys: [(phrase: String, key: String)]
    static let edges = CharacterSet.whitespacesAndNewlines.union(.init(charactersIn: ".,!?"))

    public init(appNames: [String]) {
        self.appNames = appNames
        appKeys = appNames.map { ($0, SoundAlike.key($0)) }
    }

    public func parse(_ speech: String) -> ParseResult {
        let request = Self.stripFillers(speech.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !Self.normalize(request).isEmpty else { return .empty }
        if let wish = lastWish(in: request) { return parse(wish) }
        if let mail = MailRequest.read(Self.normalize(request), speech) { return .write(mail) }
        if let reply = MailReply.read(Self.normalize(request), speech) { return .reply(reply) }
        if let commands = sequence(request) { return .local(commands) }
        if let page = MacPlaces.toSwitch(Self.normalize(request)) { return .headStart([.openURL(page)], speech) }
        if ["check for updates", "update my mac", "update my computer", "update macos", "check for software updates"].contains(Self.normalize(request)), let page = MacPlaces.address("update settings") { return .local([.openURL(page)]) }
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

    /// "Write me a poem" asks for something new, "write hello" is the text itself.
    private static func isToCompose(_ text: String) -> Bool {
        QuickRequest.match("write (?:me |down |us )?(?:a|an|some|my|down|the)? ?.*\\b(?:poem|letter|story|essay|song|speech|list|note|tweet|post|caption|review|summary|script|resume|report|bio|blog|article|description|toast|invitation|down)\\b.*|write (?:me )?(?:a|an) (?:message|text|email|reply|speech) (?:to|for|about) .+", normalize(text)) != nil
    }

    /// "Open Gmail, YouTube and my calendar". Every one has to be known.
    private func openingAll(_ phrase: String) -> [Command]? {
        guard let list = Self.remainder(of: phrase, after: ["open "]), list.contains(" and ") || list.contains(",") else { return nil }
        let names = list.replacing(", and ", with: ",").replacing(" and ", with: ",").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let all = names.map { single($0.hasPrefix("open ") ? $0 : "open " + $0) }
        guard names.count > 1, all.allSatisfy({ if case .openURL? = $0 { true } else if case .openApp? = $0 { true } else { false } }) else { return nil }
        return all.compactMap(\.self)
    }

    /// "Close both tabs", and "close YouTube and Wikipedia".
    private func closingAll(_ phrase: String) -> [Command]? {
        let verb = "(?:close|shut|exit|quit|get rid of)", tabs = "(?: (?:tabs?|taps?|pages?|websites?|sites?|windows?))?", those = "(?:the |those |these |my |your )?", again = "(?: (?:you (?:just )?opened|now|down|up|again))?"
        if QuickRequest.match("\(verb) (?:both(?: of)?(?: them| those| these| the)?\(tabs)|them both|\(those)(?:last )?(?:two|2)\(tabs))\(again)", phrase) != nil { return [.closeOpened(2)] }
        if QuickRequest.match("\(verb) (?:all )?\(those)(?:last )?(?:three|3)\(tabs)\(again)", phrase) != nil { return [.closeOpened(3)] }
        if QuickRequest.match("\(verb) (?:them|those|these|them all|all of (?:them|those|these)\(tabs)|(?:the|those|these) (?:tabs|pages|websites|sites)|everything you (?:just )?opened|all(?: the)? (?:tabs|pages) you (?:just )?opened)\(again)", phrase) != nil { return [.closeOpened(nil)] }
        guard let list = QuickRequest.match("\(verb) (.+(?:,| and ).+)", phrase)?[0] else { return nil }
        let names = list.replacing(" and ", with: ",").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let all = names.map { single($0.hasPrefix("close ") ? $0 : "close " + $0) }
        guard names.count > 1, all.allSatisfy({ if case .closeSite? = $0 { true } else if case .quitApp? = $0 { true } else { false } }) else { return nil }
        return all.compactMap(\.self)
    }

    private func sequence(_ text: String) -> [Command]? {
        // On a website that plays things, "and play" belongs to that website.
        if let parts = QuickRequest.match("(?:open|go to|launch|start) (.+?) and (?:play|put on|watch) .+", Self.normalize(text)), let site = Site.named(parts[0]), !site.names.contains("youtube") { return nil }
        if let all = openingAll(Self.normalize(text)) { return all }
        if let all = closingAll(Self.normalize(text)) { return all }
        if let (left, right) = QuickRequest.sideBySide(Self.normalize(text)), let one = single("open " + left), let two = single("open " + right) { return [one, .placeWindow(.left), two, .placeWindow(.right)] }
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
        if let words = Self.remainder(of: text, after: ["type ", "write "]), !Self.isToCompose(text) { return .type(words) }
        let phrase = Self.corrected(Self.normalize(text.replacing(". ", with: " ")))
        if let site = Site.namedAlone(phrase) { return .openURL(site.home) }
        if let command = Phrasebook.fixed[phrase] { return command }
        if ["check my calendar", "show my calendar", "open my calendar", "what's on my calendar"].contains(phrase), true { return exactApp("calendar").map(Command.openApp) ?? .openURL("https://calendar.google.com") }
        if ["check my messages", "open my messages", "show my messages"].contains(phrase), let app = exactApp("messages") { return .openApp(app) }
        if ["word", "excel", "powerpoint", "outlook"].contains(afterOpening(phrase)), let office = app(afterOpening(phrase)) { return .openApp(office) }
        if let named = exactApp(afterOpening(phrase)) { return .openApp(named) }
        if let quick = QuickRequest.read(phrase), quick.isWhole, quick.commands.count == 1, !hasFollowingCommand(Self.withoutSiteOpening(phrase)) { return quick.commands.first }
        if let query = Self.remainder(of: phrase, after: ["search the web for ", "look up ", "search for ", "google "]) {
            return hasFollowingCommand(query) ? nil : .searchWeb(query)
        }
        if let name = QuickRequest.match("(?:close|exit|quit)(?: the| my)? (.+?)(?: tab| page| website)?", phrase)?[0], exactApp(name) == nil, let site = Site.named(name) { return .closeSite(site.names[0]) }
        if let name = Self.remainder(of: phrase, after: ["quit ", "close "]) { return app(name).map(Command.quitApp) }
        if let name = Self.remainder(of: phrase, after: Self.opening) {
            return (Site.named(name)?.home ?? MacPlaces.address(name)).map(Command.openURL) ?? app(name).map(Command.openApp) ?? Self.url(name).map(Command.openURL)
        }
        if let target = Self.remainder(of: phrase, after: ["click on ", "click ", "tap ", "select "]) { return click(target) }
        if let keys = Self.remainder(of: phrase, after: ["press ", "hit "]) { return Self.combo(keys).map(Command.press) }
        return nil
    }

    private static let opening = ["open ", "launch ", "switch to ", "go to ", "start ", "pull up ", "bring up ", "take me to ", "visit ", "show me ", "go back to ", "switch back to "]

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

    static func normalize(_ text: String) -> String {
        PlainSpeech.cleaned(text.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: edges))
    }

    private static func stripFillers(_ text: String) -> String {
        let text = String(text.drop { ", .;".contains($0) }), lower = text.lowercased()
        guard let filler = Phrasebook.fillers.first(where: { lower.hasPrefix($0) && lower.dropFirst($0.count).first.map { " ,.".contains($0) } == true }) else { return text }
        return stripFillers(String(text.dropFirst(filler.count)))
    }

    private static func remainder(of text: String, after prefixes: [String]) -> String? {
        guard let prefix = prefixes.first(where: { text.lowercased().hasPrefix($0) }) else { return nil }
        let rest = String(text.dropFirst(prefix.count))
        return rest.isEmpty ? nil : rest
    }
}

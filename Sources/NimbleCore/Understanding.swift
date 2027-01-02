/// Works out what someone meant when the words don't make sense, from the other guesses of the speech system and from how it sounds.
/// Only looks at short requests nothing else understood, so what was heard right is never changed.
extension CommandParser {
    private static let longest = 6
    private static let shortestExact = 5, shortestClose = 7
    private static let shortestName = 4, shortestCloseName = 6

    public func understand(_ heard: String, guesses: [String] = []) -> String {
        guard case .needsAI = parse(heard), heard.split(separator: " ").count <= Self.longest else { return heard }
        let others = guesses.filter { !Self.isPart($0, of: heard) }
        if let guess = others.first(where: isSafe) { return guess }
        for text in [heard] + others {
            if let meant = soundsLike(Self.normalize(text)) { return meant }
        }
        return heard
    }

    /// Only things that open, close, move or take back. Never typing, clicking or quitting on a guess.
    private func isSafe(_ guess: String) -> Bool {
        guard case .local(let commands) = parse(guess) else { return false }
        return commands.allSatisfy(Self.isHarmless)
    }

    private static func isHarmless(_ command: Command) -> Bool {
        switch command {
        case .openApp, .openURL, .scroll, .placeWindow, .volume, .media, .undoLast, .closeLast, .closeOpened, .closeSite, .showNumbers, .stop: true
        case .press(let combo): combo != KeyCombo("q", [.command, .control]) && combo.key != "v"
        default: false
        }
    }

    /// A guess that only leaves words out says less than what was heard.
    private static func isPart(_ guess: String, of heard: String) -> Bool {
        let words = Set(normalize(heard).split(separator: " ")), other = Set(normalize(guess).split(separator: " "))
        return other.isStrictSubset(of: words) || other.isEmpty
    }

    // MARK: Sounds

    private static let phrases: [(phrase: String, key: String)] = Phrasebook.fixed.filter { isHarmless($0.value) }.keys.sorted().map { ($0, SoundAlike.key($0)) }
        + [("close it", SoundAlike.key("clothes it")), ("close it", SoundAlike.key("close set")), ("close it", SoundAlike.key("closed it")), ("close it", SoundAlike.key("closer it"))]
    private static let sites: [(phrase: String, key: String)] = Site.all.flatMap(\.names).filter { Site.namedAlone($0) != nil }.map { ($0, SoundAlike.key($0)) }

    private func soundsLike(_ phrase: String) -> String? {
        if let meant = Self.best(phrase, in: Self.phrases, exact: Self.shortestExact, close: Self.shortestClose, same: { Phrasebook.fixed[$0] }) { return meant }
        let words = phrase.split(separator: " ", maxSplits: 1)
        guard words.count == 2, ["apan"].contains(SoundAlike.key(String(words[0]))) || phrase.hasPrefix("go to ") else { return nil }
        let name = String(phrase.hasPrefix("go to ") ? phrase.dropFirst(6)[...] : words[1]), bare = Self.withoutArticle(name)
        // "Open the menu" is about the screen, so only names said without "the" are guessed.
        guard !name.hasPrefix("the "), !name.hasPrefix("this "), !name.hasPrefix("that ") else { return nil }
        if Site.named(bare) != nil || appKeys.contains(where: { $0.phrase.lowercased() == bare }) { return "open " + bare }
        return Self.best(bare, in: Self.sites + appKeys, exact: Self.shortestName, close: Self.shortestCloseName, same: { Site.named($0)?.home ?? $0 }).map { "open " + $0 }
    }

    /// A known way "close it" is misheard, listed by its own sound.
    private static func isAlias(_ item: (phrase: String, key: String)) -> Bool { item.phrase == "close it" }
    private static func withoutArticle(_ name: String) -> String { name.hasPrefix("my ") ? String(name.dropFirst(3)) : name }

    /// The one that sounds the same, or else the only one that nearly does. Two different ones are never chosen between.
    private static func best<Meaning: Equatable>(_ said: String, in list: [(phrase: String, key: String)], exact: Int, close: Int, same: (String) -> Meaning) -> String? {
        let key = SoundAlike.key(said)
        func only(_ found: [(phrase: String, key: String)]) -> String? {
            guard let first = found.first, found.allSatisfy({ same($0.phrase) == same(first.phrase) }) else { return nil }
            return first.phrase
        }
        if key.count >= exact, let found = only(list.filter { $0.key == key && (isAlias($0) || SoundAlike.isSpelledAlike($0.phrase, said)) }) { return found }
        return key.count >= close ? only(list.filter { $0.key.count >= close - 1 && SoundAlike.isClose($0.key, key) && !isAlias($0) && SoundAlike.isSpelledAlike($0.phrase, said) }) : nil
    }
}

import Foundation

/// Well-known websites, so opening or searching one needs no AI.
struct Site: Sendable {
    let names: [String]
    let home: String
    /// The search page, with {} where the words go.
    let search: String?

    /// Places inside the site. A full address when it lives somewhere else.
    let pages: [String: String]

    init(_ names: String..., home: String, search: String? = nil, pages: [String: String] = [:]) {
        self.init(names: names, home: home, search: search, pages: pages)
    }

    init(names: [String], home: String, search: String?, pages: [String: String] = [:]) {
        self.names = names
        self.home = home
        self.search = search
        self.pages = pages
    }

    private static let byName: [String: Site] = Dictionary((all + more).flatMap { site in site.names.flatMap { [($0, site), (joined($0), site)] } }, uniquingKeysWith: { first, _ in first })
    private static func joined(_ name: String) -> String { name.replacing(" ", with: "") }

    static func named(_ spoken: String) -> Site? {
        var name = spoken
        for beginning in ["the ", "my "] where name.hasPrefix(beginning) { name = String(name.dropFirst(beginning.count)) }
        for ending in [" website", " web site", " site", " page", " homepage", " home page", ".com", " dot com", " app"] where name.hasSuffix(ending) { name = String(name.dropLast(ending.count)) }
        // Speech often splits or joins a name: "you tube", "face book".
        return byName[spoken] ?? byName[name] ?? (name.count > 3 ? byName[joined(name)] : nil)
    }

    /// The names that are also everyday words, so saying one alone could mean anything.
    private static let plainWords: Set<String> = [
        "word", "excel", "powerpoint",
        "x", "max", "target", "slack", "notion", "threads", "medium", "apple", "zoom", "teams", "drive", "docs", "sheets", "slides", "translate", "office",
        "indeed", "steam", "google", "claude", "booking", "messenger", "marketplace", "wix", "ups", "you", "you two", "you too", "uber", "stripe", "copilot",
        "ig", "yt", "fb", "fiver", "insta", "monday", "wise", "discover card", "subway", "signal", "vice", "wired", "puma", "poe", "runway", "buffer", "hinge",
        "kick", "brilliant", "genius", "loom", "sony", "dell", "hp", "chime", "chase", "calm", "guardian", "economist", "polygon", "angi", "ally bank", "gusto",
        "plex", "box", "nimble", "swish", "meet up", "meetup", "next door", "headspace", "suno", "tidal", "axios", "bumble", "tinder", "roku", "ulta", "nba",
        "nfl", "mlb", "nhl", "ufc", "fifa", "irs", "nasa", "samsung", "microsoft", "tesla", "nike", "minecraft", "fortnite", "thesaurus", "speed test",
        "mistral", "evernote", "fidelity", "vanguard", "turo", "zara", "emirates", "enterprise rent a car",
    ]
    static func namedAlone(_ spoken: String) -> Site? { plainWords.contains(spoken) ? nil : named(spoken) }

    /// The address of a place inside the site, such as "history".
    func page(_ spoken: String) -> String? {
        var name = spoken
        for beginning in ["the ", "my "] where name.hasPrefix(beginning) { name = String(name.dropFirst(beginning.count)) }
        for ending in [" page", " tab", " section", " folder"] where name.hasSuffix(ending) { name = String(name.dropLast(ending.count)) }
        guard let place = pages[name] ?? pages[name + "s"] else { return nil }
        return place.hasPrefix("https://") ? place : home + place
    }

    func address(for words: String) -> String? {
        search.map { home + $0.replacingOccurrences(of: "{}", with: Self.encoded(words)) }
    }

    /// Everything but plain letters and digits is encoded, so spoken words can never change where a link goes.
    static func encoded(_ words: String) -> String {
        words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    }
}

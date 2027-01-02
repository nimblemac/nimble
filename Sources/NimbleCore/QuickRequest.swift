import Foundation

/// Understands everyday requests on the Mac itself, so they start at once instead of waiting for an AI.
struct QuickRequest: Equatable {
    let commands: [Command]
    /// True when these steps are all they asked for. Otherwise the AI goes on from the opened page.
    let isWhole: Bool
    /// What only the person can answer once the steps are done.
    let question: String?

    init(commands: [Command], isWhole: Bool, question: String? = nil) {
        self.commands = commands
        self.isWhole = isWhole
        self.question = question
    }

    init(command: Command, isWhole: Bool) { self.init(commands: [command], isWhole: isWhole) }

    static let find = "(?:search for|search|find me|find|look for|look up|show me|get me|i want|i need)"
    private static let book = "(?:book me|book|reserve)"
    /// Words that point at the person or the screen. Only the AI can see what they mean.
    static let pointing: Set<String> = [
        "my", "mine", "our", "this", "that", "these", "those", "it", "its", "here", "there", "them", "one", "ones", "same", "you", "your",
        "screen", "page", "window", "tab", "button", "menu", "file", "folder", "home", "work", "email", "message",
    ]
    /// Words that ask for a choice, so opening a list is only the start.
    private static let choosing: Set<String> = [
        "best", "top", "cheapest", "cheap", "newest", "latest", "nicest", "first", "highest", "lowest", "under", "below", "compare", "recommend",
    ]
    static let nextStep = "\\s+(?:and|then|and then)\\s+(?:play|open|click|buy|book|add|send|tell|compare|pick|choose|show|put|save|watch|read|order|give)\\b.*$"
    private static let afterPlace = "\\s+(?:for|from|with|under|below|on|next|this|tonight|tomorrow|near|that|between|at|and|by|around|in|close|over)\\b.*$"
    static let longestPlace = 4

    /// Tried in this order. The most exact ones come first.
    private static let readers: [@Sendable (String) -> QuickRequest?] = [
        { macThing($0) }, { timing($0) }, { playing($0) }, { mail($0) }, { mailSearch($0) }, { result($0) }, { calendar($0) }, { make($0) }, { sitePage($0) }, { siteSearch($0) }, { finding($0) }, { shopping($0) }, { nearby($0) },
        { hotel($0) }, { flight($0) }, { directions($0) }, { messaging($0) }, { reaching($0) }, { language($0) }, { music($0) }, { question($0) }, { unknownSite($0) }, { plainSearch($0) },
    ]

    static func read(_ phrase: String) -> QuickRequest? {
        for reader in readers { if let found = reader(phrase) { return found } }
        return nil
    }

    // MARK: Kinds of request

    static let inbox = "https://mail.google.com/mail/u/0/"

    static func mail(_ phrase: String) -> QuickRequest? {
        let mail = "(?:e-?mails?|mail|inbox|gmail)(?: inbox)?"
        if match("(?:check|open|show|show me|read|see|go to|pull up)(?: all)?(?: of)?(?: my| the)?(?: new| unread| latest)? \(mail)", phrase) != nil
            || match("(?:do i have|are there|any)(?: i)?(?: any)? new \(mail)", phrase) != nil {
            return .init(command: .openURL(phrase.contains("unread") ? inbox + "#search/is%3Aunread" : inbox), isWhole: true)
        }
        if match("(?:check|open|show|show me|go to)(?: all)?(?: my| the)?(?: e-?mail| gmail)? drafts", phrase) != nil {
            return .init(command: .openURL(inbox + "#drafts"), isWhole: true)
        }
        if match("send (?:all|all of)(?: my| the| these)?(?: draft)? (?:e-?mails?|drafts?)", phrase) != nil {
            return .init(command: .openURL(inbox + "#drafts"), isWhole: false)
        }
        if match("(?:write|compose|start|send|draft|create)(?: me)?(?: an?)?(?: new)? e-?mail", phrase) != nil {
            return .init(command: .openURL(inbox + "?view=cm&fs=1&tf=1"), isWhole: true)
        }
        if match("(?:write|compose|send|draft)(?: an?)?(?: new)? e-?mail (?:to|saying|about) .+", phrase) != nil {
            return .init(command: .openURL(inbox + "?view=cm&fs=1&tf=1"), isWhole: false)
        }
        return nil
    }

    private static let places = ["first": 1, "1st": 1, "top": 1, "second": 2, "2nd": 2, "third": 3, "3rd": 3, "fourth": 4, "4th": 4, "fifth": 5, "5th": 5]
    private static let pick = "(?:open|play|watch|click|click on|show me|pick|choose|select) (?:the )?(\\w+)(?: (?:video|result|link|one|hotel|item|product|song|listing|place))"

    /// "Play the second video", counted on the page that is open.
    static func result(_ phrase: String) -> QuickRequest? {
        match(pick, phrase).flatMap { places[$0[0]] }.map { .init(command: .openResult($0), isWhole: true) }
    }

    private static let games: Set<String> = ["chess", "game", "games", "sudoku", "solitaire", "wordle", "checkers", "tetris", "poker", "minecraft", "roblox", "fortnite", "snake", "cards", "blackjack", "pong", "tag", "golf"]

    /// "Play" with a name after it is nearly always a song or a video.
    private static func music(_ phrase: String) -> QuickRequest? {
        guard let site = Site.named("youtube") else { return nil }
        if let parts = match("(?:watch|show me|find|find me) (?:some )?(.+) videos?", phrase), !points(parts[0]), !chooses(parts[0]), let address = site.address(for: parts[0] + " videos") {
            return .init(command: .openURL(address), isWhole: true)
        }
        let named = "(?:play|put on) (?:me )?(?:the song|a song by|songs by|music by|the video|a video of|a video about|some) (.+)"
        guard let wanted = (match(named, phrase) ?? match("play (?:me )?(.+)", phrase))?[0], words(wanted).isDisjoint(with: games) else { return nil }
        return play(wanted, on: site)
    }

    /// Opens the results and starts the first one.
    static func play(_ words: String, on site: Site) -> QuickRequest? {
        guard !points(words), !chooses(words), cut(words, nextStep) == words, let address = site.address(for: withoutArticle(words)) else { return nil }
        return .init(commands: [.openURL(address), .openResult(1)], isWhole: true)
    }

    private static func siteSearch(_ phrase: String) -> QuickRequest? {
        if let parts = match("(?:open|go to|launch|start) (.+?) and (?:play|put on|watch) (.+)", phrase), let site = Site.named(parts[0]), site.names.contains("youtube"),
           let playing = play(parts[1], on: site) { return playing }
        if let parts = match("(?:open|go to|launch|start) (.+?) and (?:play|put on|watch) (.+)", phrase), let site = Site.named(parts[0]), let list = search(site, parts[1], isWhole: false) { return list }
        let opening = "(?:open|go to|pull up|launch) (.+?) and (?:search for|search|look for|look up|find) (.+)"
        for pattern in [opening, "search (?:on )?(.+?) for (.+)"] {
            if let parts = match(pattern, phrase), let site = Site.named(parts[0]) { return search(site, parts[1], isWhole: true) }
        }
        if let parts = match("\(find) (.+) on (.+)", phrase), let site = Site.named(parts[1]) { return search(site, parts[0], isWhole: true) }
        if let parts = match("(?:play|watch|put on|buy|order|book) (.+) (?:on|from) (.+)", phrase), let site = Site.named(parts[1]) {
            if site.names.contains("youtube"), let playing = play(parts[0], on: site) { return playing }
            return search(site, parts[0], isWhole: false)
        }
        return nil
    }

    static func search(_ site: Site, _ words: String, isWhole: Bool) -> QuickRequest? {
        let wanted = cut(words, nextStep), subject = withoutArticle(wanted)
        if wanted == words, let list = filtered(site, words) { return .init(command: .openURL(list), isWhole: isWhole) }
        guard !points(subject), let address = site.address(for: subject) else { return nil }
        // "Search YouTube for cats and play the first one"
        if isWhole, !chooses(subject), let page = URL(string: address), ResultLinks.isKnown(page),
           let next = match("\(NSRegularExpression.escapedPattern(for: wanted))\\s+(?:and then|and|then)\\s+(.+)", words),
           let chosen = result(next[0]) { return .init(commands: [.openURL(address)] + chosen.commands, isWhole: true) }
        return .init(command: .openURL(address), isWhole: isWhole && wanted == words && !chooses(subject))
    }

    private static func nearby(_ phrase: String) -> QuickRequest? {
        guard let parts = match("(?:\(find) )?(.+) near me", phrase), parts[0].split(separator: " ").count <= longestPlace else { return nil }
        let subject = withoutArticle(parts[0])
        guard !points(subject) else { return nil }
        return .init(command: .openURL("https://www.google.com/maps/search/" + Site.encoded(subject + " near me")), isWhole: !chooses(subject))
    }

    private static let topRated = "&order=bayesian_review_score"
    private static let hotelOrders: [Set<String>: String] = [
        ["cheap", "cheapest", "lowest"]: "&order=price", ["best", "nicest", "highest", "top", "good", "nice", "great"]: topRated,
    ]

    private static func hotel(_ phrase: String) -> QuickRequest? {
        guard let parts = match("(\(find)|\(book)) (.*?)\\b(hotels?(?: rooms?)?|places? to stay) in (.+)", phrase) else { return nil }
        let place = cut(parts[3], afterPlace)
        guard !points(parts[1]), !points(place), place.split(separator: " ").count <= longestPlace,
              let address = Site.named("booking")?.address(for: place) else { return nil }
        let isBooking = match(book, parts[0]) != nil, isList = parts[2].hasSuffix("s") && !isBooking
        let wishes = words(parts[1]).subtracting(["a", "an", "the", "some", "me"])
        let order = wishes.isEmpty ? (isBooking ? topRated : "") : hotelOrders.first { wishes.isSubset(of: $0.key) }?.value
        let stay = Stay.read(String(parts[3].dropFirst(place.count)))
        if let order, let stay { return .init(command: .openURL(address + stay.query + order), isWhole: !isBooking) }
        guard let order, place == parts[3] else { return .init(command: .openURL(address), isWhole: false) }
        if isBooking {
            return .init(commands: [.openURL(address + order), .openResult(1)], isWhole: false, question: "Which dates, and how many people?")
        }
        return .init(command: .openURL(address + order), isWhole: isList)
    }

    private static func flight(_ phrase: String) -> QuickRequest? {
        guard let parts = match("(\(find)|\(book)) (.*?)\\b(flights? (?:.+ )?to .+)", phrase), !points(phrase) else { return nil }
        let wanted = cut(parts[2], nextStep)
        guard let address = Site.named("google flights")?.address(for: wanted) else { return nil }
        let isList = parts[2].hasPrefix("flights") && match(book, parts[0]) == nil
        return .init(command: .openURL(address), isWhole: isList && wanted == parts[2] && !chooses(phrase))
    }

    private static func directions(_ phrase: String) -> QuickRequest? {
        if let parts = match("(?:show me |get me |give me |get )?(?:directions|the way|how do i get|how do you get) from (.+?) to (.+)", phrase), !points(parts[0]), !points(parts[1]) {
            return .init(command: .openURL("https://www.google.com/maps/dir/?api=1&origin=\(Site.encoded(parts[0]))&destination=\(Site.encoded(parts[1]))"), isWhole: true)
        }
        guard let parts = match("(?:show me |get me |give me |get )?(?:directions|navigate|the way|how do i get|how long does it take to (?:drive|get|walk|bike)) to (.+)", phrase), !points(parts[0]),
              Site.named(parts[0]) == nil, !parts[0].contains(".") else { return nil }
        return .init(command: .openURL("https://www.google.com/maps/dir/?api=1&destination=" + Site.encoded(parts[0])), isWhole: true)
    }

    private static func question(_ phrase: String) -> QuickRequest? {
        if match("what time is it in (.+)", phrase) != nil { return .init(command: .searchWeb(phrase), isWhole: true) }
        if match("(?:what's|what is|how's|how is|show me|check)?(?: the)? ?weather(?: .+)?", phrase) != nil { return .init(command: .searchWeb(phrase), isWhole: true) }
        let isQuestion = match("(?:what is|what's|what are|who is|who's|who was|when is|when was|where is|how do i|how do you|how to|how old|how tall|how far|how much is|how many|why do|why is) (.+)", phrase) != nil
            || match("(?:the )?weather(?: .+)?", phrase) != nil
        let subject = phrase.replacingOccurrences(of: "how do you ", with: "")
        let isChoice = match("(?:find|find me|show me|search for|look for) (?:the )?(?:best|top|cheapest|newest|latest) .+", phrase) != nil
        guard isQuestion || isChoice, !points(subject), !isAboutScreen(subject), match(".*" + nextStep, phrase) == nil else { return nil }
        return .init(command: .searchWeb(phrase), isWhole: true)
    }

    // MARK: Words

    static func words(_ text: String) -> Set<String> {
        Set(text.split { !$0.isLetter && !$0.isNumber }.map(String.init))
    }
    static func points(_ text: String) -> Bool { !words(text).isDisjoint(with: pointing) }
    static func chooses(_ text: String) -> Bool { !words(text).isDisjoint(with: choosing) }

    static func cut(_ text: String, _ pattern: String) -> String {
        text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
    }

    static func withoutArticle(_ text: String) -> String { cut(text, "^(?:a|an|some|the|me) ") }

    /// The bracketed parts, only when the whole phrase fits.
    static func match(_ pattern: String, _ phrase: String) -> [String]? {
        guard let regex = Patterns.ready("^(?:\(pattern))$"),
              let found = regex.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase)) else { return nil }
        return (0..<found.numberOfRanges).dropFirst().map { index in
            Range(found.range(at: index), in: phrase).map { String(phrase[$0]).trimmingCharacters(in: .whitespaces) } ?? ""
        }
    }
}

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

    private init(command: Command, isWhole: Bool) { self.init(commands: [command], isWhole: isWhole) }

    private static let find = "(?:search for|search|find me|find|look for|look up|show me|get me|i want|i need)"
    private static let book = "(?:book me|book|reserve)"
    /// Words that point at the person or the screen. Only the AI can see what they mean.
    private static let pointing: Set<String> = [
        "my", "mine", "our", "this", "that", "these", "those", "it", "its", "here", "there", "them", "one", "ones", "same", "you", "your",
        "screen", "page", "window", "tab", "button", "menu", "file", "folder", "home", "work", "email", "message",
    ]
    /// Words that ask for a choice, so opening a list is only the start.
    private static let choosing: Set<String> = [
        "best", "top", "cheapest", "cheap", "newest", "latest", "nicest", "first", "highest", "lowest", "under", "below", "compare", "recommend",
    ]
    private static let nextStep = "\\s+(?:and|then|and then)\\s+(?:play|open|click|buy|book|add|send|tell|compare|pick|choose|show|put|save|watch|read|order|give)\\b.*$"
    private static let afterPlace = "\\s+(?:for|from|with|under|below|on|next|this|tonight|tomorrow|near|that|between|at|and|by|around|in|close|over)\\b.*$"
    private static let longestPlace = 4

    static func read(_ phrase: String) -> QuickRequest? {
        mail(phrase) ?? result(phrase) ?? siteSearch(phrase) ?? nearby(phrase) ?? hotel(phrase) ?? flight(phrase) ?? directions(phrase) ?? music(phrase) ?? question(phrase)
    }

    // MARK: Kinds of request

    private static let inbox = "https://mail.google.com/mail/u/0/"

    static func mail(_ phrase: String) -> QuickRequest? {
        let mail = "(?:e-?mails?|mail|inbox|gmail)(?: inbox)?"
        if match("(?:check|open|show|show me|read|see|go to|pull up)(?: all)?(?: of)?(?: my| the)?(?: new| unread| latest)? \(mail)", phrase) != nil
            || match("(?:do i have|are there|any)(?: i)?(?: any)? new \(mail)", phrase) != nil {
            return .init(command: .openURL(inbox), isWhole: true)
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
    private static func result(_ phrase: String) -> QuickRequest? {
        match(pick, phrase).flatMap { places[$0[0]] }.map { .init(command: .openResult($0), isWhole: true) }
    }

    private static func music(_ phrase: String) -> QuickRequest? {
        guard let parts = match("(?:play|put on) (?:me )?(?:the song|a song by|songs by|music by|the video|a video of|a video about) (.+)", phrase),
              let site = Site.named("youtube") else { return nil }
        return play(parts[0], on: site)
    }

    /// Opens the results and starts the first one.
    private static func play(_ words: String, on site: Site) -> QuickRequest? {
        guard !points(words), !chooses(words), cut(words, nextStep) == words, let address = site.address(for: withoutArticle(words)) else { return nil }
        return .init(commands: [.openURL(address), .openResult(1)], isWhole: true)
    }

    private static func siteSearch(_ phrase: String) -> QuickRequest? {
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

    private static func search(_ site: Site, _ words: String, isWhole: Bool) -> QuickRequest? {
        let wanted = cut(words, nextStep), subject = withoutArticle(wanted)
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
        guard let parts = match("(?:show me |get me |give me )?(?:directions|navigate|the way|how do i get) to (.+)", phrase), !points(parts[0]),
              Site.named(parts[0]) == nil, !parts[0].contains(".") else { return nil }
        return .init(command: .openURL("https://www.google.com/maps/dir/?api=1&destination=" + Site.encoded(parts[0])), isWhole: true)
    }

    private static func question(_ phrase: String) -> QuickRequest? {
        if match("what time is it in (.+)", phrase) != nil { return .init(command: .searchWeb(phrase), isWhole: true) }
        let isQuestion = match("(?:what is|what's|what are|who is|who's|who was|when is|when was|where is|how do i|how do you|how to|how old|how tall|how far|how much is|how many|why do|why is) (.+)", phrase) != nil
            || match("(?:the )?weather(?: .+)?", phrase) != nil
        let subject = phrase.replacingOccurrences(of: "how do you ", with: "")
        let isChoice = match("(?:find|find me|show me|search for|look for) (?:the )?(?:best|top|cheapest|newest|latest) .+", phrase) != nil
        guard isQuestion || isChoice, !points(subject), match(".*" + nextStep, phrase) == nil else { return nil }
        return .init(command: .searchWeb(phrase), isWhole: true)
    }

    // MARK: Words

    private static func words(_ text: String) -> Set<String> {
        Set(text.split { !$0.isLetter && !$0.isNumber }.map(String.init))
    }
    private static func points(_ text: String) -> Bool { !words(text).isDisjoint(with: pointing) }
    private static func chooses(_ text: String) -> Bool { !words(text).isDisjoint(with: choosing) }

    private static func cut(_ text: String, _ pattern: String) -> String {
        text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
    }

    private static func withoutArticle(_ text: String) -> String { cut(text, "^(?:a|an|some|the|me) ") }

    /// The bracketed parts, only when the whole phrase fits.
    private static func match(_ pattern: String, _ phrase: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$"),
              let found = regex.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase)) else { return nil }
        return (0..<found.numberOfRanges).dropFirst().map { index in
            Range(found.range(at: index), in: phrase).map { String(phrase[$0]).trimmingCharacters(in: .whitespaces) } ?? ""
        }
    }
}

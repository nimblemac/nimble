import Foundation

/// What Nimble knows how to do on everyday sites, so it goes straight to the right place.
extension QuickRequest {
    private static let going = "(?:open|go to|show me|show|check|see|view|pull up|bring up|launch|visit|take me to|look at|find)"

    // MARK: Pages inside a site

    /// Said without a site, these nearly always mean the same one.
    private static let usual: [String: (site: String, page: String)] = [
        "orders": ("amazon", "orders"), "order history": ("amazon", "orders"), "cart": ("amazon", "cart"), "shopping cart": ("amazon", "cart"), "wish list": ("amazon", "wish list"), "wishlist": ("amazon", "wish list"),
        "subscriptions": ("youtube", "subscriptions"), "watch history": ("youtube", "history"), "youtube history": ("youtube", "history"), "watch later": ("youtube", "watch later"), "liked videos": ("youtube", "liked videos"),
        "liked songs": ("spotify", "liked songs"), "playlists": ("spotify", "playlists"), "recent files": ("google drive", "recent"), "recent documents": ("google drive", "recent"), "shared with me": ("google drive", "shared with me"),
        "sent emails": ("gmail", "sent"), "sent mail": ("gmail", "sent"), "spam": ("gmail", "spam"), "spam folder": ("gmail", "spam"), "junk mail": ("gmail", "spam"), "starred emails": ("gmail", "starred"), "unread emails": ("gmail", "unread"),
        "scheduled emails": ("gmail", "scheduled"), "pull requests": ("github", "pull requests"), "linkedin messages": ("linkedin", "messages"), "dms": ("instagram", "dms"), "watchlist": ("imdb", "watchlist"),
    ]

    static func sitePage(_ phrase: String) -> QuickRequest? {
        if let site = match("(?:use|browse|scroll|log in to|log into) (.+)", phrase).flatMap({ Site.named($0[0]) }) ?? match("(?:watch|put on|play) (.+)", phrase).flatMap({ Site.namedAlone($0[0]) }) { return .init(command: .openURL(site.home), isWhole: true) }
        if let site = match("(?:check|check on|look at|see|view|show me|browse) (?:my |the )?(.+)", phrase).flatMap({ Site.named($0[0]) }) { return .init(command: .openURL(site.home), isWhole: true) }
        let place = match("\(going) (.+)", phrase)?[0] ?? phrase
        func open(_ address: String?) -> QuickRequest? { address.map { .init(command: .openURL($0), isWhole: true) } }
        if let parts = match("(.+) (?:on|in|from|at) (.+)", place), let page = Site.named(parts[1])?.page(parts[0]) { return open(page) }
        let name = cut(place, "^(?:my|the) ")
        if let known = usual[name] { return open(Site.named(known.site)?.page(known.page)) }
        // "youtube history": the site first, then the place.
        let parts = name.replacing("'s ", with: " ").split(separator: " ").map(String.init)
        for count in (1..<max(parts.count, 1)).reversed() {
            let page = parts[count...].joined(separator: " ")
            if page != "new", let found = Site.named(parts[..<count].joined(separator: " "))?.page(page) { return open(found) }
        }
        return nil
    }

    /// A website Nimble doesn't know. The results show the real one, which is safer than guessing an address.
    private static let notNames: Set<String> = ["last", "first", "the", "previous", "next", "same", "other", "new", "main", "right"]
    static func unknownSite(_ phrase: String) -> QuickRequest? {
        guard let name = match("\(going) (?:the )?(.+?)(?:'s)? (?:website|web site|homepage|home page)", phrase)?[0] ?? match("visit (?:the )?(.+)", phrase)?[0],
              Site.named(name) == nil, words(name).isDisjoint(with: notNames), !points(name), name.split(separator: " ").count <= longestPlace else { return nil }
        return .init(command: .searchWeb(name), isWhole: true)
    }

    // MARK: Something new

    private static let blank: [(words: String, address: String, title: String?)] = [
        ("(?:google )?(?:doc|docs|document)|word document|word doc", "https://docs.google.com/document/create", "title"),
        ("(?:google )?(?:sheet|sheets|spreadsheet)|excel sheet|excel file", "https://docs.google.com/spreadsheets/create", "title"),
        ("(?:google )?(?:slides|slide deck|slideshow|presentation|powerpoint)", "https://docs.google.com/presentation/create", "title"),
        ("(?:google )?(?:form|survey)", "https://docs.google.com/forms/create", "title"),
        ("video call|video meeting|google meet|google meet call|google meet meeting|online meeting", "https://meet.new", nil),
        ("zoom|zoom call|zoom meeting", "https://zoom.us/start/videomeeting", nil), ("notion page|notion doc|page in notion", "https://notion.new", nil),
        ("figma file|figma design", "https://figma.new", nil), ("canva design|design in canva", "https://canva.new", nil),
        ("github repo|github repository|repo|repository", "https://github.com/new", nil), ("contact", "https://contacts.google.com/new", nil),
        ("calendar event|event|event in my calendar", "https://calendar.google.com/calendar/render?action=TEMPLATE", nil),
    ]

    static func make(_ phrase: String) -> QuickRequest? {
        let wish = "(?:(?:make|create|start|write|begin|add)(?: me)?(?: an?)?(?: new| blank| empty)*|open(?: me)?(?: an?)?(?: new| blank| empty)+|open an?|new|blank)"
        if match("\(wish) note", phrase) != nil { return .init(commands: [.openApp("Notes"), .press(.init("n", [.command]))], isWhole: true) }
        for kind in blank {
            guard let parts = match("\(wish) (?:\(kind.words))(?: (?:called|named|titled|about|on) (.+))?", phrase) ?? match("(?:make|create|start)(?: me)?(?: an?| my)?(?: new)? ([a-z]+) (?:\(kind.words))", phrase).flatMap({ kind.title == nil ? nil : $0 }) else { continue }
            let name = parts[0]
            if name.isEmpty { return .init(command: .openURL(kind.address), isWhole: true) }
            guard let title = kind.title else { return nil }
            return .init(command: .openURL("\(kind.address)?\(title)=\(Site.encoded(name.prefix(1).uppercased() + name.dropFirst()))"), isWhole: true)
        }
        return nil
    }

    // MARK: Email

    static func mailSearch(_ phrase: String) -> QuickRequest? {
        let verbs = "(?:find|find me|show|show me|search for|search|look for|open|read|check|get|are there any|do i have any|any)"
        guard let parts = match("\(verbs)(?: my| the| all)*(?: latest| last| newest| recent| new| unread)?(?: the)? (e-?mails?|mails?|messages? in gmail) (from|about|with|to) (.+)", phrase), !points(parts[2]),
              let gmail = Site.named("gmail") else { return nil }
        let words = ["from": "from:(\(parts[2]))", "to": "to:(\(parts[2]))"][parts[1]] ?? parts[2]
        return gmail.address(for: words).map { .init(command: .openURL($0), isWhole: parts[0].hasSuffix("s")) }
    }

    /// Opens the right inbox, then the AI finds the person.
    static func messaging(_ phrase: String) -> QuickRequest? {
        guard let parts = match("(?:message|text|dm|write to|send a message to|write|reply to) (.+) on (.+)", phrase) ?? match("send (.+) a (?:message|dm|text) on (.+)", phrase), let site = Site.named(parts[1]) else { return nil }
        return .init(command: .openURL(site.page("messages") ?? site.home), isWhole: false)
    }

    // MARK: Calendar

    static func calendar(_ phrase: String, now: Date = .now) -> QuickRequest? {
        let base = "https://calendar.google.com/calendar/"
        let asking = "(?:what's|what is|whats|show me|show|check|open|see)(?: on)?(?: my| the)? (?:calendar|schedule|agenda)(?: for| look like)?"
        if let day = match("(?:show me |tell me )?(?:\(asking)|what do i have(?: on| planned)?|what am i doing|what's happening|what's planned) (today|tomorrow|this week|next week|this month)", phrase)?[0] {
            if day == "today" { return .init(command: .openURL(base + "u/0/r/day"), isWhole: true) }
            if day.hasSuffix("month") { return .init(command: .openURL(base + "u/0/r/month"), isWhole: true) }
            if day == "this week" { return .init(command: .openURL(base + "u/0/r/week"), isWhole: true) }
            let other = Calendar.current.date(byAdding: .day, value: day == "tomorrow" ? 1 : 7, to: now) ?? now, at = Calendar.current.dateComponents([.year, .month, .day], from: other)
            return .init(command: .openURL("\(base)u/0/r/\(day == "tomorrow" ? "day" : "week")/\(at.year ?? 0)/\(at.month ?? 0)/\(at.day ?? 0)"), isWhole: true)
        }
        let kinds = "(?:meeting|call|lunch|dinner|breakfast|event|appointment|coffee|date|reminder|interview|party|class|lesson|session|workout)"
        let wish = match("(?:add|create|schedule|set up|put|make|plan)(?: me)?(?: an?| the)?(?: new)? (.+?) (?:to|on|in|into) (?:my |the )?calendar(.*)", phrase).map { "\($0[0]) \($0[1])" }
            ?? match("(?:add|create|schedule|set up|plan)(?: an?)?(?: new)? ((?:[a-z]+ )?\(kinds)\\b.+)", phrase)?[0]
        guard let wish, let event = EventTime.read(wish, now: now), !event.title.isEmpty, !points(event.title) else { return nil }
        return .init(commands: [.openURL("\(base)render?action=TEMPLATE&text=\(Site.encoded(event.title))&dates=\(event.dates)")], isWhole: true, question: "Say “click save” if it looks right")
    }

    // MARK: Shopping

    private enum Order { case cheap, best, new }
    private static let orders: [(String, Order)] = [("cheapest", .cheap), ("cheap", .cheap), ("best rated", .best), ("top rated", .best), ("best", .best), ("newest", .new), ("latest", .new)]
    private static let limit = "^(.+?) (?:under|below|for under|for less than|less than|up to|max|maximum) (?:\\$|€|£)?(\\d{1,6})(?: ?(?:dollars|bucks|euros|pounds|usd))?$"

    /// The results already sorted and with the price limit on, where the site's address allows it.
    static func filtered(_ site: Site, _ words: String) -> String? {
        var subject = withoutArticle(words), order: Order?, most: String?
        if let parts = match(String(limit.dropFirst().dropLast()), subject) { (subject, most) = (parts[0], parts[1]) }
        for (word, kind) in orders where subject.hasPrefix(word + " ") { order = kind; subject = withoutArticle(String(subject.dropFirst(word.count + 1))); break }
        guard order != nil || most != nil, !points(subject), !chooses(subject), let address = site.address(for: subject) else { return nil }
        let rules: (most: String, cheap: String, best: String?, new: String?)
        switch site.names[0] {
        case "amazon": rules = ("&high-price=", "&s=price-asc-rank", "&s=review-rank", "&s=date-desc-rank")
        case "ebay": rules = ("&_udhi=", "&_sop=15", nil, "&_sop=10")
        case "etsy": rules = ("&max=", "&order=price_asc", "&order=highest_reviews", "&order=date_desc")
        case "walmart": rules = ("&max_price=", "&sort=price_low", "&sort=best_seller", "&sort=new")
        default: return nil
        }
        let sorting: String? = switch order { case .cheap: rules.cheap; case .best: rules.best; case .new: rules.new; case nil: "" }
        return sorting.map { address + (most.map { rules.most + $0 } ?? "") + $0 }
    }

    /// A price limit without a shop: every shop at once.
    static func shopping(_ phrase: String) -> QuickRequest? {
        if let parts = match("(?:\(find) )?(.+) (?:on|from) ([a-z ]+?) (under|below|for less than) (.+)", phrase), let site = Site.named(parts[1]), let list = filtered(site, "\(parts[0]) \(parts[2]) \(parts[3])") { return .init(command: .openURL(list), isWhole: true) }
        guard let wanted = match("\(find) (.+)", phrase)?[0], let parts = match(String(limit.dropFirst().dropLast()), withoutArticle(wanted)), !points(parts[0]),
              match(".*\\b(?:hotels?|flights?|airbnbs?|apartments?|houses?|restaurants?|places?)\\b.*", parts[0]) == nil else { return nil }
        return .init(command: .openURL("https://www.google.com/search?udm=28&q=" + Site.encoded("\(parts[0]) under $\(parts[1])")), isWhole: true)
    }

    // MARK: Words

    private static let languages = [
        "spanish": "es", "french": "fr", "german": "de", "italian": "it", "portuguese": "pt", "swedish": "sv", "norwegian": "no", "danish": "da", "finnish": "fi", "dutch": "nl", "english": "en", "polish": "pl",
        "greek": "el", "turkish": "tr", "russian": "ru", "ukrainian": "uk", "arabic": "ar", "hebrew": "iw", "hindi": "hi", "chinese": "zh-CN", "japanese": "ja", "korean": "ko", "thai": "th", "vietnamese": "vi",
    ]

    static func language(_ phrase: String) -> QuickRequest? {
        if let parts = match("(?:translate|how do you say|how do i say|what's|say) (.+) (?:to|in|into) ([a-z]+)", phrase), let code = languages[parts[1]], !["it", "this", "that", "this page", "the page", "this text"].contains(parts[0]) {
            return .init(command: .openURL("https://translate.google.com/?sl=auto&tl=\(code)&text=\(Site.encoded(parts[0]))"), isWhole: true)
        }
        if let parts = match("(?:show me |open |check |what's )?(?:the )?(?:latest )?news(?: (?:about|on) (.+))?", phrase) {
            return .init(command: .openURL(parts[0].isEmpty ? "https://news.google.com" : "https://news.google.com/search?q=" + Site.encoded(parts[0])), isWhole: true)
        }
        if let parts = match("(?:define|convert|calculate|what does) (.+)", phrase), !points(parts[0]), !isAboutScreen(parts[0]) { return .init(command: .searchWeb(phrase), isWhole: true) }
        return nil
    }
}

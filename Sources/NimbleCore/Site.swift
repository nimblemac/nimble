import Foundation

/// Well-known websites, so opening or searching one needs no AI.
struct Site: Sendable {
    let names: [String]
    let home: String
    /// The search page, with {} where the words go.
    let search: String?

    static let all: [Site] = [
        .init("youtube", home: "https://www.youtube.com", search: "/results?search_query={}"),
        .init("google", home: "https://www.google.com", search: "/search?q={}"),
        .init("gmail", "google mail", home: "https://mail.google.com", search: "/mail/u/0/#search/{}"),
        .init("google drive", home: "https://drive.google.com", search: "/drive/search?q={}"),
        .init("google docs", home: "https://docs.google.com"),
        .init("google sheets", home: "https://sheets.google.com"),
        .init("google calendar", home: "https://calendar.google.com"),
        .init("google maps", home: "https://www.google.com/maps", search: "/search/{}"),
        .init("google flights", home: "https://www.google.com/travel/flights", search: "?q={}"),
        .init("amazon", home: "https://www.amazon.com", search: "/s?k={}"),
        .init("ebay", home: "https://www.ebay.com", search: "/sch/i.html?_nkw={}"),
        .init("etsy", home: "https://www.etsy.com", search: "/search?q={}"),
        .init("booking", "booking.com", home: "https://www.booking.com", search: "/searchresults.html?ss={}"),
        .init("airbnb", "air bnb", home: "https://www.airbnb.com", search: "/s/{}/homes"),
        .init("netflix", home: "https://www.netflix.com", search: "/search?q={}"),
        .init("spotify", home: "https://open.spotify.com", search: "/search/{}"),
        .init("wikipedia", home: "https://en.wikipedia.org", search: "/w/index.php?search={}"),
        .init("reddit", home: "https://www.reddit.com", search: "/search/?q={}"),
        .init("github", "git hub", home: "https://github.com", search: "/search?q={}"),
        .init("linkedin", "linked in", home: "https://www.linkedin.com", search: "/search/results/all/?keywords={}"),
        .init("pinterest", home: "https://www.pinterest.com", search: "/search/pins/?q={}"),
        .init("tiktok", "tik tok", home: "https://www.tiktok.com", search: "/search?q={}"),
        .init("twitter", home: "https://x.com", search: "/search?q={}"),
        .init("imdb", home: "https://www.imdb.com", search: "/find/?q={}"),
        .init("instagram", home: "https://www.instagram.com"),
        .init("facebook", home: "https://www.facebook.com"),
        .init("whatsapp", home: "https://web.whatsapp.com"),
        .init("chatgpt", "chat gpt", home: "https://chatgpt.com"),
        .init("claude", home: "https://claude.ai"),
        .init("canva", home: "https://www.canva.com"),
        .init("figma", home: "https://www.figma.com"),
        .init("notion", home: "https://www.notion.so"),
        .init("slack", home: "https://app.slack.com"),
        .init("twitch", home: "https://www.twitch.tv", search: "/search?term={}"),
    ]

    private init(_ names: String..., home: String, search: String? = nil) {
        self.names = names
        self.home = home
        self.search = search
    }

    static func named(_ spoken: String) -> Site? {
        var name = spoken.hasPrefix("the ") ? String(spoken.dropFirst(4)) : spoken
        for ending in [" website", " site", ".com", " dot com"] where name.hasSuffix(ending) { name = String(name.dropLast(ending.count)) }
        return all.first { $0.names.contains(name) || $0.names.contains(spoken) }
    }

    func address(for words: String) -> String? {
        search.map { home + $0.replacingOccurrences(of: "{}", with: Self.encoded(words)) }
    }

    /// Everything but plain letters and digits is encoded, so spoken words can never change where a link goes.
    static func encoded(_ words: String) -> String {
        words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    }
}

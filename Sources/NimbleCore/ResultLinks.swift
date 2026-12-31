import Foundation

/// Knows which links on a results page are the results, so "play the first one" needs no AI.
/// Google is left out on purpose: its ads look just like results.
public enum ResultLinks {
    private struct Kind { let site: String; let path: String }
    private static let kinds: [Kind] = [
        .init(site: "youtube", path: "/watch"), .init(site: "booking", path: "/hotel/"), .init(site: "amazon", path: "/dp/"),
        .init(site: "ebay", path: "/itm/"), .init(site: "etsy", path: "/listing/"), .init(site: "airbnb", path: "/rooms/"),
    ]

    /// Where the wanted result sits among the links, counting each result once. `number` starts at 1.
    public static func position(of number: Int, among links: [URL?], on page: URL) -> Int? {
        guard number > 0, let kind = kind(of: page) else { return nil }
        let current = key(page)
        var seen: Set<String> = []
        for (index, link) in links.enumerated() {
            guard let link, isResult(link, kind), key(link) != current, seen.insert(key(link)).inserted else { continue }
            if seen.count == number { return index }
        }
        return nil
    }

    public static func isKnown(_ page: URL) -> Bool { kind(of: page) != nil }

    /// True once the page that was asked for is showing, even if the site rewrote its address.
    public static func isShowing(_ wanted: URL, on page: URL) -> Bool {
        guard name(of: wanted) == name(of: page) else { return false }
        let shown = Set(values(page))
        return values(wanted).allSatisfy(shown.contains)
    }

    private static func kind(of page: URL) -> Kind? { kinds.first { $0.site == name(of: page) } }

    private static func isResult(_ link: URL, _ kind: Kind) -> Bool { name(of: link) == kind.site && link.path().contains(kind.path) }

    /// "youtube" for www.youtube.com, "amazon" for www.amazon.co.uk. An address only containing the name doesn't count.
    private static func name(of url: URL) -> String? {
        let parts = (url.host()?.lowercased() ?? "").split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return nil }
        let isTwoPartEnding = parts.count >= 3 && ["co", "com"].contains(parts[parts.count - 2])
        return parts[parts.count - (isTwoPartEnding ? 3 : 2)]
    }

    private static func key(_ url: URL) -> String {
        let video = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
        return video ?? url.path()
    }

    private static func values(_ url: URL) -> [String] {
        (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).compactMap(\.value)
            .map { $0.replacing("+", with: " ").lowercased() }
    }
}

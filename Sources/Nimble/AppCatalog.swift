import AppKit

/// Installed apps, scanned once at launch so opening one never waits on a search.
struct AppCatalog {
    let urls: [String: URL]
    var names: [String] { urls.keys.sorted() }

    static func scan() -> AppCatalog {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications",
                       "/System/Applications/Utilities", "/System/Cryptexes/App/System/Applications"]
            .map { URL(fileURLWithPath: $0) } + [home.appending(path: "Applications")]
        let apps = folders.flatMap {
            (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? []
        }.filter { $0.pathExtension == "app" }
        let finder = ("Finder", URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
        let pairs = apps.map { ($0.deletingPathExtension().lastPathComponent, $0) } + [finder]
        return AppCatalog(urls: Dictionary(pairs, uniquingKeysWith: { first, _ in first }))
    }
}

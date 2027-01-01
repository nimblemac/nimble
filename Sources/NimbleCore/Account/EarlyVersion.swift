import Foundation

/// What the server says about beta testing for the person who is logged in.
public struct EarlyVersion: Decodable, Equatable, Sendable {
    public let isTester: Bool, isOn: Bool
    public let version: String?, url: String?
    public init(isTester: Bool, isOn: Bool, version: String? = nil, url: String? = nil) {
        self.isTester = isTester; self.isOn = isOn; self.version = version; self.url = url
    }

    /// The file to download. Only a secure address on Nimble's own server counts.
    public func file(on server: URL?) -> URL? {
        guard let server, let url = url.flatMap(URL.init(string:)), url.scheme == "https", url.host() == server.host(),
              url.user() == nil, url.port == server.port else { return nil }
        return url
    }
}

/// The update to offer. When both are equally new, the one for everyone wins.
public struct Offer: Equatable, Sendable {
    public let version: String, isEarly: Bool
    public init(version: String, isEarly: Bool) { self.version = version; self.isEarly = isEarly }

    public static func best(regular: String?, early: String?, current: String) -> Offer? {
        func usable(_ version: String?) -> String? {
            version.flatMap { Release(version: $0).isWellFormed && Release.isNewer($0, than: current) ? $0 : nil }
        }
        let regular = usable(regular)
        if let early = usable(early), regular.map({ Release.isNewer(early, than: $0) }) ?? true { return Offer(version: early, isEarly: true) }
        return regular.map { Offer(version: $0, isEarly: false) }
    }
}

import CryptoKit
import Foundation

/// The parts of "Sign in with ChatGPT" that need no network: links, checks and stored details.
public struct ChatGPTAttempt: Sendable {
    public static let issuer = "https://auth.openai.com"
    public static let newClient = "dynamic_agent_client"
    public static let planScope = "chatgpt.tokens.use.direct"
    public static let resource = "https://api.openai.com/v1"
    private static let scopes = "openid profile email offline_access resource.invoke \(planScope)"

    public let state: String, nonce: String, verifier: String, redirect: String, clientID: String

    public init(port: UInt16, clientID: String?, random: () -> String = Self.random) {
        state = random()
        nonce = random()
        verifier = random()
        redirect = "http://127.0.0.1:\(port)/auth/callback"
        self.clientID = clientID ?? Self.newClient
    }

    public static func random() -> String {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }).base64URL
    }

    public func page(host: String, idToken: String? = nil) -> URL? {
        var parts = URLComponents(string: "\(Self.issuer)/api/accounts/authorize")
        var items = ["client_id": clientID, "ext_agent_host_id": host, "response_type": "code", "redirect_uri": redirect,
                     "scope": Self.scopes, "resource": Self.resource, "state": state, "nonce": nonce,
                     "code_challenge_method": "S256",
                     "code_challenge": Data(SHA256.hash(data: Data(verifier.utf8))).base64URL]
        if clientID == Self.newClient { items["agent_name_hint"] = "Nimble" }
        if let idToken { items["id_token_hint"] = idToken }
        parts?.queryItems = items.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts?.url
    }

    public struct Callback: Equatable, Sendable { public let code: String, clientID: String }
    public enum Rejected: LocalizedError, Equatable {
        case notOurs, saidNo, incomplete
        public var errorDescription: String? {
            switch self {
            case .notOurs: "That sign-in didn't come from Nimble. Please try again."
            case .saidNo: "ChatGPT sign-in was cancelled."
            case .incomplete: "ChatGPT sign-in didn't finish. Please try again."
            }
        }
    }

    /// `path` is what the browser asked our own Mac for, such as /auth/callback?code=…
    public func accept(path: String) throws -> Callback {
        guard let parts = URLComponents(string: path), parts.path == "/auth/callback" else { throw Rejected.notOurs }
        func value(_ name: String) -> String? {
            let found = parts.queryItems?.filter { $0.name == name } ?? []
            return found.count == 1 ? found[0].value : nil
        }
        guard value("state") == state, value("iss").map({ $0 == Self.issuer }) ?? true else { throw Rejected.notOurs }
        if let error = value("error") { throw error == "access_denied" ? Rejected.saidNo : Rejected.incomplete }
        guard let code = value("code"), !code.isEmpty else { throw Rejected.incomplete }
        let issued = value("client_id")
        if clientID == Self.newClient {
            guard let issued, !issued.isEmpty, issued != Self.newClient else { throw Rejected.incomplete }
            return Callback(code: code, clientID: issued)
        }
        guard issued == nil || issued == clientID else { throw Rejected.notOurs }
        return Callback(code: code, clientID: clientID)
    }
}

/// Saved as one item, so a new token never sits beside an old one.
public struct ChatGPTTokens: Codable, Equatable, Sendable {
    public let clientID: String, subject: String, email: String
    public let idToken: String, access: String, refresh: String
    public let expires: Date
    public let scopes: [String]
    private static let headStart: TimeInterval = 300

    public init(clientID: String, subject: String, email: String, idToken: String, access: String, refresh: String,
                expires: Date, scopes: [String]) {
        self.clientID = clientID; self.subject = subject; self.email = email
        self.idToken = idToken; self.access = access; self.refresh = refresh
        self.expires = expires; self.scopes = scopes
    }
    public var canUsePlan: Bool { scopes.contains(ChatGPTAttempt.planScope) }
    public func isFresh(at now: Date) -> Bool { expires.timeIntervalSince(now) > Self.headStart }
    public func renewed(access: String, refresh: String, expires: Date) -> ChatGPTTokens {
        .init(clientID: clientID, subject: subject, email: email, idToken: idToken, access: access, refresh: refresh,
              expires: expires, scopes: scopes)
    }
}

public extension Data {
    var base64URL: String {
        base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }
    init?(base64URL text: String) {
        let plain = text.replacing("-", with: "+").replacing("_", with: "/")
        self.init(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))
    }
}

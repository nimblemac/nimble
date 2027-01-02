#if NIMBLE_PREVIEW
import CryptoKit
import Foundation

/// A pretend server inside preview copies only, so every page works before the real accounts exist.
/// It is left out of the app that customers get.
final class PreviewServer: URLProtocol, @unchecked Sendable {
    static let host = "preview.nimble.invalid"
    static let code = "123456"
    private static let store = UserDefaults.standard
    private static let day = 86_400.0

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host() == host }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let (status, body) = Self.reply(url, request.httpMethod ?? "GET", fields)
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: body, options: .fragmentsAllowed)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    /// The system hands bodies over as a stream here.
    private var fields: [String: String] {
        guard let stream = request.httpBodyStream else { return [:] }
        stream.open()
        defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(buffer, count: count) }
        let all = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return all.compactMapValues { $0 as? String }
    }

    private static func reply(_ url: URL, _ method: String, _ fields: [String: String]) -> (Int, Any) {
        let email = fields["email"] ?? store.string(forKey: "preview.email") ?? ""
        let known = store.string(forKey: "preview.email"), lock = store.string(forKey: "preview.lock")
        switch url.path() {
        case "/auth/v1/signup":
            if known == email, store.bool(forKey: "preview.confirmed") { return fail("user_already_exists") }
            store.set(email, forKey: "preview.email")
            store.set(hash(fields["password"]), forKey: "preview.lock")
            store.set(false, forKey: "preview.confirmed")
            return (200, ["id": "preview", "email": email])
        case "/auth/v1/token" where url.query()?.contains("refresh") == true: return (200, session(email))
        case "/auth/v1/token":
            guard known == email, lock == hash(fields["password"]) else { return fail("invalid_credentials") }
            return store.bool(forKey: "preview.confirmed") ? (200, session(email)) : fail("email_not_confirmed")
        case "/auth/v1/verify":
            guard fields["token"] == code, known == email else { return fail("otp_expired") }
            store.set(true, forKey: "preview.confirmed")
            return (200, session(email))
        case "/auth/v1/user":
            store.set(hash(fields["password"]), forKey: "preview.lock")
            return (200, ["id": "preview"])
        case "/rest/v1/rpc/my_plan":
            // For trying the AI as often as you like: defaults write <bundle id> preview.unlimited -bool true
            if store.bool(forKey: "preview.unlimited") { return (200, [["status": "free", "cancel_at_period_end": false, "billing_interval": "month"]]) }
            guard let start = store.object(forKey: "preview.start") as? Date else { return (200, [Any]()) }
            let end = start.addingTimeInterval(7 * day).ISO8601Format()
            return (200, [["status": "trialing", "trial_end": end, "current_period_end": end, "cancel_at_period_end": false, "billing_interval": ["yearly": "year", "team": "team"][store.string(forKey: "preview.plan") ?? ""] ?? "month"]])
        case "/rest/v1/rpc/add_usage": return (200, NSNull())
        case "/functions/v1/checkout":
            if fields["plan"] == "team", email.hasSuffix("@gmail.com") { return fail("company_email_needed") }
            store.set(Date.now, forKey: "preview.start")
            store.set(fields["plan"], forKey: "preview.plan")
            return (200, ["success": true, "data": ["url": "https://checkout.stripe.com/preview"]])
        case "/functions/v1/portal": return (200, ["success": true, "data": ["url": "https://billing.stripe.com/preview"]])
        case "/functions/v1/delete-account":
            for key in ["email", "lock", "confirmed", "start"] { store.removeObject(forKey: "preview.\(key)") }
            return (200, ["success": true])
        case "/v1/models": return (200, ["data": [["id": "preview-small"], ["id": "preview-large"]]])
        default: return (200, [String: String]())
        }
    }

    private static func fail(_ code: String) -> (Int, Any) { (400, ["error_code": code]) }
    private static func hash(_ text: String?) -> String { SHA256.hash(data: Data("preview\(text ?? "")".utf8)).description }
    private static func session(_ email: String) -> [String: Any] {
        ["access_token": "preview", "refresh_token": "preview", "expires_in": 3600, "user": ["id": "preview", "email": email]]
    }
}
#endif

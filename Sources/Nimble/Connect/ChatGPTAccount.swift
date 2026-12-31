import AppKit
import Network
import NimbleCore

/// Signs in with ChatGPT and keeps the sign-in fresh. The password is typed on OpenAI's page, never here.
actor ChatGPTAccount {
    private let vault: Vault
    private var renewal: Task<ChatGPTTokens, Error>?
    private static let usualPort: UInt16 = 1455
    private static let longestWait: Duration = .seconds(300)
    private static let tokenURL = URL(string: "\(ChatGPTAttempt.issuer)/api/accounts/oauth/token")!
    private static let revokeURL = URL(string: "\(ChatGPTAttempt.issuer)/api/accounts/oauth/revoke")!
    private static let keysURL = URL(string: "\(ChatGPTAttempt.issuer)/.well-known/jwks.json")!
    private static let deadCodes: Set<String> = ["invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired",
                                                 "refresh_token_invalidated", "refresh_token_reused"]

    private struct Reply: Decodable { let access_token: String; let refresh_token: String; let id_token: String?; let expires_in: Double; let scope: String? }

    init(vault: Vault) { self.vault = vault }

    var email: String? { (try? vault.value(.chatGPT, as: ChatGPTTokens.self))?.email }

    func signIn() async throws -> ChatGPTTokens {
        let (listener, port) = try await listen()
        defer { listener.stop() }
        let attempt = ChatGPTAttempt(port: port, clientID: try savedClient())
        guard let page = attempt.page(host: try host()) else { throw AIProblem.signInAgain }
        await MainActor.run { _ = NSWorkspace.shared.open(page) }
        let callback = try await firstAnswer(listener, for: attempt)
        let reply = try await exchange(["grant_type": "authorization_code", "client_id": callback.clientID, "code": callback.code,
                                        "code_verifier": attempt.verifier, "redirect_uri": attempt.redirect, "resource": ChatGPTAttempt.resource])
        let keys = try await Web.send(URLRequest(url: Self.keysURL, timeoutInterval: 20))
        guard keys.status == 200, let idToken = reply.id_token else { throw AIProblem.signInAgain }
        let who = try IDToken.check(idToken, keys: keys.data, issuer: ChatGPTAttempt.issuer, audience: callback.clientID,
                                    nonce: attempt.nonce, now: .now)
        let tokens = ChatGPTTokens(clientID: callback.clientID, subject: who.subject, email: who.email, idToken: idToken,
                                   access: reply.access_token, refresh: reply.refresh_token, expires: .now + reply.expires_in,
                                   scopes: (reply.scope ?? "").split(separator: " ").map(String.init))
        try vault.save(Data(callback.clientID.utf8), as: .chatGPTClient)
        try vault.save(value: tokens, as: .chatGPT)
        guard tokens.canUsePlan else { throw AIProblem.planNotEligible }
        return tokens
    }

    /// Requests share one renewal, because each refresh token works only once.
    func accessToken() async throws -> String {
        guard let tokens = try vault.value(.chatGPT, as: ChatGPTTokens.self) else { throw AIProblem.signInAgain }
        if tokens.isFresh(at: .now) { return tokens.access }
        if let renewal { return try await renewal.value.access }
        let task = Task { try await renew(tokens) }
        renewal = task
        defer { renewal = nil }
        return try await task.value.access
    }

    /// Returns false when OpenAI couldn't be reached to confirm it.
    func signOut() async throws -> Bool {
        let tokens = try vault.value(.chatGPT, as: ChatGPTTokens.self)
        try vault.remove(.chatGPT)
        guard let tokens else { return true }
        let reply = try? await Web.send(Web.form(Self.revokeURL, ["token": tokens.refresh, "token_type_hint": "refresh_token", "client_id": tokens.clientID]))
        return reply?.status == 200
    }

    private func renew(_ tokens: ChatGPTTokens) async throws -> ChatGPTTokens {
        let reply = try await exchange(["grant_type": "refresh_token", "client_id": tokens.clientID, "refresh_token": tokens.refresh,
                                        "resource": ChatGPTAttempt.resource])
        guard try vault.value(.chatGPT, as: ChatGPTTokens.self)?.refresh == tokens.refresh else { throw AIProblem.signInAgain } // Disconnected meanwhile.
        let fresh = tokens.renewed(access: reply.access_token, refresh: reply.refresh_token, expires: .now + reply.expires_in)
        try vault.save(value: fresh, as: .chatGPT)
        return fresh
    }

    private func exchange(_ fields: [String: String]) async throws -> Reply {
        let (data, status) = try await Web.send(Web.form(Self.tokenURL, fields))
        if status == 200 { return try JSONDecoder().decode(Reply.self, from: data) }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let code = json?["error"] as? String ?? (json?["error"] as? [String: Any])?["code"] as? String ?? ""
        if Self.deadCodes.contains(code) {
            if fields["grant_type"] == "refresh_token" { try vault.remove(.chatGPT) }
            throw AIProblem.signInAgain
        }
        throw status >= 500 ? AIProblem.busy : AIProblem.failed(status)
    }

    /// Prefers the plan-approved client built into the app, then the one issued on this Mac.
    private func savedClient() throws -> String? { try AppSetup.current.chatGPTClient ?? vault.text(.chatGPTClient) }

    private func host() throws -> String {
        if let saved = try vault.text(.host) { return saved }
        let new = "urn:uuid:\(UUID().uuidString.lowercased())"
        try vault.save(Data(new.utf8), as: .host)
        return new
    }

    private func listen() async throws -> (CallbackListener, UInt16) {
        if let usual = NWEndpoint.Port(rawValue: Self.usualPort), let listener = try? CallbackListener(port: usual) {
            if let port = try? await listener.start() { return (listener, port) }
            listener.stop()
        }
        let listener = try CallbackListener(port: .any)
        return (listener, try await listener.start())
    }

    /// Any web page can knock on this address, so replies that aren't for this sign-in are ignored.
    private func firstAnswer(_ listener: CallbackListener, for attempt: ChatGPTAttempt) async throws -> ChatGPTAttempt.Callback {
        try await withThrowingTaskGroup(of: ChatGPTAttempt.Callback.self) { group in
            group.addTask {
                for await path in listener.paths {
                    do { return try attempt.accept(path: path) } catch ChatGPTAttempt.Rejected.notOurs { continue }
                }
                throw CancellationError()
            }
            group.addTask { try await Task.sleep(for: Self.longestWait); throw ChatGPTAttempt.Rejected.incomplete }
            defer { group.cancelAll() }
            guard let answer = try await group.next() else { throw CancellationError() }
            return answer
        }
    }
}

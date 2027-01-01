import Foundation
import NimbleCore

/// Talks to Nimble's own server about the account and the plan. Passwords pass straight through and are never kept.
actor AccountService {
    enum Problem: LocalizedError, Equatable {
        case notSetUp, wrongLogin, notConfirmed, alreadyExists, weakPassword, wrongCode, tooMany, signedOut, planExists, paymentProblem, full, companyEmail, teamExists, robot, server
        var errorDescription: String? {
            switch self {
            case .notSetUp: "This copy of Nimble isn't connected to a server yet."
            case .wrongLogin: "That email and password don't match."
            case .notConfirmed: "Confirm your email first."
            case .alreadyExists: "You already have an account. Log in instead."
            case .weakPassword: "Pick a stronger password."
            case .wrongCode: "That code is wrong or too old."
            case .tooMany: "Too many tries. Wait a few minutes."
            case .signedOut: "Please log in again."
            case .planExists: "You already have a plan."
            case .paymentProblem: "Your last payment didn't go through. Update your card."
            case .full: "Early access is full right now. You haven't been charged."
            case .companyEmail: "The team plan needs an account with your company email. Log out and sign up with that one."
            case .teamExists: "Your company already has a team plan, but its places are taken."
            case .robot: "We couldn't check that you're a person. Try again."
            case .server: "Nimble's server had a problem. Try again soon."
            }
        }
    }
    enum CodeKind: String { case signup, recovery }

    struct Session: Codable, Equatable {
        let access: String, refresh: String, expires: Date, userID: String, email: String
    }
    struct Checked: Codable, Equatable { let userID: String; let plan: Subscription?; let at: Date }

    private struct Reply: Decodable {
        struct User: Decodable { let id: String; let email: String? }
        let access_token: String, refresh_token: String, expires_in: Double, user: User
    }
    private struct SignUp: Encodable { let email: String, password: String, data: SignUpConsent, gotrue_meta_security: RobotProof? }
    private struct LogIn: Encodable { let email: String, password: String, gotrue_meta_security: RobotProof? }
    private struct AskForCode: Encodable { let email: String, type: String?, gotrue_meta_security: RobotProof? }
    private struct Envelope: Decodable {
        struct Link: Decodable { let url: String? }
        let success: Bool; let data: Link?
    }

    private let vault: Vault
    private let setup: AppSetup
    private var renewal: Task<Session, Error>?
    private static let headStart: TimeInterval = 120

    init(vault: Vault = .main, setup: AppSetup = .current) {
        self.vault = vault
        self.setup = setup
    }

    nonisolated func savedSession() -> Session? { try? vault.value(.session, as: Session.self) }
    nonisolated func savedPlan() -> Checked? { try? vault.value(.plan, as: Checked.self) }

    // MARK: Account

    /// Returns true when they still need to type the code we emailed.
    /// The terms they accepted, and that they are 18 or older, are saved with the account.
    func signUp(email: String, password: String, consent: SignUpConsent) async throws -> Bool {
        let body = SignUp(email: email, password: password, data: consent, gotrue_meta_security: await RobotCheck.proof())
        let (data, _) = try await call("auth/v1/signup", body: body)
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return true }
        try keep(reply)
        return false
    }

    func logIn(email: String, password: String) async throws {
        try keep(try await reply("auth/v1/token?grant_type=password", LogIn(email: email, password: password, gotrue_meta_security: await RobotCheck.proof())))
    }

    func confirm(_ code: String, email: String, kind: CodeKind) async throws {
        try keep(try await reply("auth/v1/verify", ["type": kind.rawValue, "email": email, "token": code]))
    }

    func resend(to email: String, kind: CodeKind) async throws {
        let proof = await RobotCheck.proof()
        switch kind {
        case .signup: _ = try await call("auth/v1/resend", body: AskForCode(email: email, type: "signup", gotrue_meta_security: proof))
        case .recovery: _ = try await call("auth/v1/recover", body: AskForCode(email: email, type: nil, gotrue_meta_security: proof))
        }
    }

    func setPassword(_ password: String) async throws {
        _ = try await call("auth/v1/user", method: "PUT", body: ["password": password], as: try await session())
    }

    func logOut() async throws {
        if let session = savedSession() { _ = try? await call("auth/v1/logout?scope=local", body: [String: String](), as: session) }
        try forget()
    }

    /// Cancels the plan and erases the account on the server, then on this Mac.
    func deleteAccount() async throws {
        _ = try await call("functions/v1/delete-account", body: [String: String](), as: try await session())
        try forget()
    }

    // MARK: Plan

    func refreshPlan() async throws -> Checked {
        let session = try await session()
        // Their own plan, or their company's. The server works out which from the account itself.
        let (data, _) = try await call("rest/v1/rpc/my_plan", body: [String: String](), as: session)
        let checked = Checked(userID: session.userID, plan: try Subscription.decode(data), at: .now)
        try vault.save(value: checked, as: .plan)
        return checked
    }

    func checkoutPage(_ offer: PlanOffer) async throws -> URL { try await page("checkout", ["plan": offer.rawValue]) }
    func billingPage() async throws -> URL { try await page("portal") }

    private func page(_ name: String, _ body: [String: String] = [:]) async throws -> URL {
        let (data, _) = try await call("functions/v1/\(name)", body: body, as: try await session())
        guard let reply = try? JSONDecoder().decode(Envelope.self, from: data), reply.success,
              let url = reply.data?.url.flatMap(URL.init(string:)), url.scheme == "https",
              let host = url.host(), host == "stripe.com" || host.hasSuffix(".stripe.com") else { throw Problem.server }
        return url
    }

    // MARK: Leaving, reviews and the welcome

    enum LeaveStep: String { case why, offer, cancel, keep }
    struct Leaving: Decodable { let hasOffer: Bool }

    func leave(_ step: LeaveStep, reason: CancelReason? = nil) async throws -> Leaving {
        struct Reply: Decodable { let data: Leaving? }
        let body = ["step": step.rawValue, "reason": reason?.rawValue].compactMapValues { $0 }
        let (data, _) = try await call("functions/v1/leave", body: body, as: try await session())
        guard let answer = try? JSONDecoder().decode(Reply.self, from: data).data else { throw Problem.server }
        return answer
    }

    func send(_ review: Review) async throws { _ = try await call("rest/v1/rpc/add_review", body: review, as: try await session()) }

    func feedback() async throws -> Feedback {
        let (data, _) = try await call("rest/v1/rpc/my_feedback", body: [String: String](), as: try await session())
        guard let answer = try? JSONDecoder().decode(Feedback.self, from: data) else { throw Problem.server }
        return answer
    }

    /// Whether they test early versions, and the newest one they may have.
    func early() async throws -> EarlyVersion {
        struct Reply: Decodable { let data: EarlyVersion? }
        let (data, _) = try await call("functions/v1/beta", body: ["do": "latest"], as: try await session())
        guard let answer = try? JSONDecoder().decode(Reply.self, from: data).data else { throw Problem.server }
        return answer
    }

    func testEarly(_ isOn: Bool) async throws {
        struct Ask: Encodable { let `do` = "switch"; let isOn: Bool }
        _ = try await call("functions/v1/beta", body: Ask(isOn: isOn), as: try await session())
    }

    /// Asks for the welcome email. The server sends it once, and Nimble works fine without it.
    func sayHello() async {
        guard let session = try? await session() else { return }
        _ = try? await call("functions/v1/hello", body: [String: String](), as: session)
    }

    // MARK: Usage

    /// Adds this Mac's counts to the account. Quiet when it can't: they wait for the next time.
    /// Only throws when the sign-in has run out.
    func sendUsage(isLaunch: Bool) async throws {
        guard let person = savedSession()?.userID else { return }
        Usage.start(for: person)
        guard Usage.isDue(for: person, isLaunch: isLaunch) else { return }
        let session: Session
        do { session = try await self.session() } catch Problem.signedOut { throw Problem.signedOut } catch { return }
        guard let count = Usage.take(for: session.userID, isLaunch: isLaunch) else { return }
        if await shouldRetry(count, as: session) { Usage.putBack(count, for: session.userID) }
    }

    private func shouldRetry(_ count: UsageCount, as session: Session) async -> Bool {
        guard let request = try? request("rest/v1/rpc/add_usage", body: count, as: session) else { return true }
        do {
            // Not through Web.send, which hides whether the connection broke before or after sending.
            let (_, response) = try await Web.session.data(for: request)
            return UsageQueue.shouldRetry(status: (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch { return UsageQueue.shouldRetry(error) }
    }

    // MARK: Behind the scenes

    private func session() async throws -> Session {
        guard let saved = try vault.value(.session, as: Session.self) else { throw Problem.signedOut }
        if saved.expires.timeIntervalSinceNow > Self.headStart { return saved }
        if let renewal { return try await renewal.value }
        let task = Task {
            do {
                let fresh = try await reply("auth/v1/token?grant_type=refresh_token", ["refresh_token": saved.refresh])
                guard savedSession()?.refresh == saved.refresh else { throw Problem.signedOut } // Logged out meanwhile.
                return try keep(fresh)
            }
            catch Problem.wrongLogin { try forget(); throw Problem.signedOut }
        }
        renewal = task
        defer { renewal = nil }
        return try await task.value
    }

    private func forget() throws {
        Usage.dropQueue()
        try vault.remove(.session)
        try vault.remove(.plan)
    }

    @discardableResult private func keep(_ reply: Reply) throws -> Session {
        let session = Session(access: reply.access_token, refresh: reply.refresh_token, expires: .now + reply.expires_in,
                              userID: reply.user.id, email: reply.user.email ?? "")
        if savedPlan()?.userID != session.userID { try vault.remove(.plan) }
        try vault.save(value: session, as: .session)
        Usage.start(for: session.userID)
        return session
    }

    private func reply(_ path: String, _ body: some Encodable) async throws -> Reply {
        let (data, _) = try await call(path, body: body)
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw Problem.server }
        return reply
    }

    private func request(_ path: String, method: String = "POST", body: (some Encodable)?, as session: Session?) throws -> URLRequest {
        guard let server = setup.server, let url = URL(string: "\(server.absoluteString)/\(path)") else { throw Problem.notSetUp }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue(setup.publicKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session?.access ?? setup.publicKey)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        return request
    }

    private func call(_ path: String, method: String = "POST", body: (some Encodable)?, as session: Session? = nil) async throws -> (Data, Int) {
        let (data, status) = try await Web.send(try request(path, method: method, body: body, as: session))
        guard (200..<300).contains(status) else { throw Self.problem(data, status, isSignedIn: session != nil) }
        return (data, status)
    }

    private static func problem(_ data: Data, _ status: Int, isSignedIn: Bool) -> Problem {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let code = json?["error_code"] as? String ?? (json?["error"] as? [String: Any])?["code"] as? String ?? json?["error"] as? String ?? ""
        switch code {
        case "invalid_credentials", "invalid_grant", "refresh_token_not_found", "refresh_token_already_used", "session_not_found": return .wrongLogin
        case "email_not_confirmed": return .notConfirmed
        case "user_already_exists", "email_exists": return .alreadyExists
        case "weak_password", "same_password": return .weakPassword
        case "otp_expired", "otp_disabled": return .wrongCode
        case "over_request_rate_limit", "over_email_send_rate_limit": return .tooMany
        case "captcha_failed": return .robot
        case "already_subscribed": return .planExists
        case "payment_problem": return .paymentProblem
        case "early_access_full": return .full
        case "company_email_needed": return .companyEmail
        case "team_exists": return .teamExists
        default: break
        }
        if status == 429 { return .tooMany }
        return status == 401 && isSignedIn ? .signedOut : .server
    }
}

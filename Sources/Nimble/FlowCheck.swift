#if NIMBLE_TOOLS && NIMBLE_PREVIEW
import Foundation
import NimbleCore

/// Walks through the whole account against the pretend server, using its own saved sign-ins.
enum FlowCheck {
    static func run(vault: Vault) async throws {
        let account = AccountService(vault: vault), email = "tester@example.com"
        let first = UUID().uuidString, second = UUID().uuidString // Made up on every run, never shown.
        defer { Vault.Item.allCases.forEach { try? vault.remove($0) } }

        check("sign-up asks for a code", try await account.signUp(email: email, password: first, consent: consent()))
        check("not signed in before the code", account.savedSession() == nil)
        check("log in needs a confirmed email", await fails(.notConfirmed) { try await account.logIn(email: email, password: first) })
        check("wrong code is refused", await fails(.wrongCode) { try await account.confirm("000000", email: email, kind: .signup) })
        try await account.confirm(PreviewServer.code, email: email, kind: .signup)
        check("signed in after the code", account.savedSession()?.email == email)
        check("same email can't sign up twice", await fails(.alreadyExists) { _ = try await account.signUp(email: email, password: first, consent: consent()) })
        check("no plan yet", try await account.refreshPlan().plan == nil)
        check("checkout opens Stripe", try await account.checkoutPage(.yearly).host() == "checkout.stripe.com")
        let checked = try await account.refreshPlan()
        check("trial has started", Access.decide(checked.plan, checked: checked.at, now: .now).isAllowed)
        check("trial is over by day 11", !Access.decide(checked.plan, checked: .now + 10.5 * 86_400, now: .now + 10.5 * 86_400).isAllowed)
        try await account.setPassword(second)
        try await account.logOut()
        check("logging out clears the sign-in", account.savedSession() == nil && account.savedPlan() == nil)
        check("old password stops working", await fails(.wrongLogin) { try await account.logIn(email: email, password: first) })
        try await account.logIn(email: email, password: second)
        let time = ContinuousClock().measure { _ = account.savedPlan(); _ = account.savedSession(); _ = AIHub(vault: vault).connection }
        check("plan check before a command takes under 20 ms (\(time))", time < .milliseconds(20))
        check("no password saved", try Vault.Item.allCases.allSatisfy { item in
            let saved = try vault.text(item) ?? ""
            return !saved.contains(first) && !saved.contains(second)
        })
        try await account.deleteAccount()
        check("deleting clears everything", account.savedSession() == nil)
        check("deleted account can't log in", await fails(.wrongLogin) { try await account.logIn(email: email, password: second) })
    }

    /// Leaves the preview signed in, so the later pages can be looked at.
    static func signInPreview() async throws {
        let account = AccountService()
        _ = try await account.signUp(email: "tester@example.com", password: UUID().uuidString, consent: consent())
        try await account.confirm(PreviewServer.code, email: "tester@example.com", kind: .signup)
        _ = try await account.refreshPlan()
    }

    private static func consent() throws -> SignUpConsent {
        guard let consent = SignUpConsent(terms: "test", acceptsTerms: true, isAdult: true) else { throw AccountService.Problem.server }
        return consent
    }

    private static func check(_ name: String, _ isRight: Bool) { print(isRight ? "ok  " : "FAIL", name) }
    private static func fails(_ expected: AccountService.Problem, _ work: () async throws -> Void) async -> Bool {
        do { try await work(); return false } catch { return error as? AccountService.Problem == expected }
    }
}
#endif

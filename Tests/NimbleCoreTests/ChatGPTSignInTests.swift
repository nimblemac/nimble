import Foundation
import Security
import Testing
@testable import NimbleCore

private func attempt(_ client: String? = nil) -> ChatGPTAttempt { .init(port: 1455, clientID: client) }

@Test func signInPageCarriesEveryRequiredPart() throws {
    let first = attempt(), url = try #require(first.page(host: "urn:uuid:1"))
    let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
    let items = Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
    #expect(items["client_id"] == "dynamic_agent_client" && items["agent_name_hint"] == "Nimble")
    #expect(items["redirect_uri"] == "http://127.0.0.1:1455/auth/callback")
    #expect(items["code_challenge"] != first.verifier && items["code_challenge"]?.count == 43)
    #expect(items["scope"]?.contains("chatgpt.tokens.use.direct") == true)
    #expect(attempt("oaiapp_1").page(host: "h")?.absoluteString.contains("agent_name_hint") == false)
    #expect(attempt().state != attempt().state)
}

@Test func acceptsOnlyItsOwnCallback() throws {
    let first = attempt()
    #expect(try first.accept(path: "/auth/callback?code=c&state=\(first.state)&client_id=oaiapp_1") == .init(code: "c", clientID: "oaiapp_1"))
    #expect(throws: ChatGPTAttempt.Rejected.notOurs) { try first.accept(path: "/auth/callback?code=c&state=wrong&client_id=x") }
    #expect(throws: ChatGPTAttempt.Rejected.notOurs) { try first.accept(path: "/callback?code=c&state=\(first.state)") }
    #expect(throws: ChatGPTAttempt.Rejected.notOurs) { try first.accept(path: "/auth/callback?state=\(first.state)&state=x&code=c") }
    #expect(throws: ChatGPTAttempt.Rejected.notOurs) { try first.accept(path: "/auth/callback?code=c&state=\(first.state)&iss=https://evil.com&client_id=x") }
    #expect(throws: ChatGPTAttempt.Rejected.incomplete) { try first.accept(path: "/auth/callback?code=c&state=\(first.state)") }
    #expect(throws: ChatGPTAttempt.Rejected.saidNo) { try first.accept(path: "/auth/callback?error=access_denied&state=\(first.state)") }
    let again = attempt("oaiapp_1")
    #expect(try again.accept(path: "/auth/callback?code=c&state=\(again.state)").clientID == "oaiapp_1")
    #expect(throws: ChatGPTAttempt.Rejected.notOurs) { try again.accept(path: "/auth/callback?code=c&state=\(again.state)&client_id=other") }
}

/// Signs with a throwaway key made for the test, so the real check runs for real.
private struct Signer {
    let key: SecKey, keys: Data
    init() throws {
        key = try #require(SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary, nil))
        let open = try #require(SecKeyCopyPublicKey(key))
        let der = try #require(SecKeyCopyExternalRepresentation(open, nil)) as Data
        // PKCS#1: SEQUENCE(4) INTEGER(4 + leading zero) 256-byte modulus, INTEGER(2) 3-byte exponent.
        let modulus = Data(der[9..<265]), exponent = Data(der.suffix(3))
        keys = try JSONSerialization.data(withJSONObject: ["keys": [["kid": "k", "kty": "RSA", "n": modulus.base64URL, "e": exponent.base64URL]]])
    }
    func token(_ changes: [String: Any] = [:], alg: String = "RS256") throws -> String {
        let claims: [String: Any] = ["iss": "i", "aud": "a", "sub": "s", "email": "e", "nonce": "n", "iat": 1000, "exp": 2000].merging(changes) { $1 }
        let head = try JSONSerialization.data(withJSONObject: ["alg": alg, "kid": "k"]).base64URL
        let text = "\(head).\(try JSONSerialization.data(withJSONObject: claims).base64URL)"
        let signature = try #require(SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data(text.utf8) as CFData, nil)) as Data
        return "\(text).\(signature.base64URL)"
    }
    func check(_ token: String) throws -> IDToken {
        try IDToken.check(token, keys: keys, issuer: "i", audience: "a", nonce: "n", now: Date(timeIntervalSince1970: 1500))
    }
}

@Test func acceptsAGenuineTokenAndRejectsForgeries() throws {
    let signer = try Signer()
    #expect(try signer.check(signer.token()) == IDToken(subject: "s", email: "e"))
    for change in [["iss": "x"], ["aud": "x"], ["nonce": "x"], ["exp": 1400], ["iat": 1900], ["sub": ""]] as [[String: Any]] {
        #expect(throws: IDToken.Invalid.self) { try signer.check(signer.token(change)) }
    }
    #expect(throws: IDToken.Invalid.self) { try signer.check(signer.token(alg: "none")) }
    #expect(throws: IDToken.Invalid.self) { try signer.check(try Signer().token()) }
    let parts = try signer.token().split(separator: ".")
    let forged = try JSONSerialization.data(withJSONObject: ["iss": "i", "aud": "a", "sub": "other", "nonce": "n", "iat": 1000, "exp": 2000]).base64URL
    #expect(throws: IDToken.Invalid.self) { try signer.check("\(parts[0]).\(forged).\(parts[2])") }
}

@Test func planUseNeedsItsOwnPermission() {
    func tokens(_ scopes: [String]) -> ChatGPTTokens {
        .init(clientID: "c", subject: "s", email: "", idToken: "", access: "", refresh: "", expires: Date(timeIntervalSince1970: 1000), scopes: scopes)
    }
    #expect(!tokens(["openid"]).canUsePlan)
    #expect(tokens(["openid", "chatgpt.tokens.use.direct"]).canUsePlan)
    #expect(tokens([]).isFresh(at: Date(timeIntervalSince1970: 600)))
    #expect(!tokens([]).isFresh(at: Date(timeIntervalSince1970: 800)))
}

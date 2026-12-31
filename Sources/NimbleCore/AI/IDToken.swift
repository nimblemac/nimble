import Foundation
import Security

/// Checks that an ID token was really signed by OpenAI, for us, for this attempt.
public struct IDToken: Equatable, Sendable {
    public struct Invalid: Error, Equatable {}
    public let subject: String, email: String
    private static let slack: TimeInterval = 5

    public static func check(_ token: String, keys: Data, issuer: String, audience: String, nonce: String?, now: Date) throws -> IDToken {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, let header = json(parts[0]), let claims = json(parts[1]),
              let signature = Data(base64URL: parts[2]), header["alg"] as? String == "RS256",
              let id = header["kid"] as? String, let key = publicKey(id, in: keys),
              SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data("\(parts[0]).\(parts[1])".utf8) as CFData,
                                    signature as CFData, nil) else { throw Invalid() }
        let audiences = claims["aud"] as? [String] ?? (claims["aud"] as? String).map { [$0] } ?? []
        guard claims["iss"] as? String == issuer, audiences.contains(audience),
              let expires = claims["exp"] as? TimeInterval, now.timeIntervalSince1970 < expires + slack,
              let issued = claims["iat"] as? TimeInterval, issued <= now.timeIntervalSince1970 + slack,
              nonce == nil || claims["nonce"] as? String == nonce,
              let subject = claims["sub"] as? String, !subject.isEmpty else { throw Invalid() }
        return IDToken(subject: subject, email: claims["email"] as? String ?? "")
    }

    private static func json(_ part: String) -> [String: Any]? {
        Data(base64URL: part).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    private static func publicKey(_ id: String, in set: Data) -> SecKey? {
        let keys = (try? JSONSerialization.jsonObject(with: set) as? [String: Any])?["keys"] as? [[String: Any]] ?? []
        guard let key = keys.first(where: { $0["kid"] as? String == id && $0["kty"] as? String == "RSA" }),
              let n = (key["n"] as? String).flatMap(Data.init(base64URL:)),
              let e = (key["e"] as? String).flatMap(Data.init(base64URL:)) else { return nil }
        let der = wrap(0x30, number(n) + number(e))
        return SecKeyCreateWithData(der as CFData, [kSecAttrKeyType: kSecAttrKeyTypeRSA,
                                                    kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary, nil)
    }

    private static func number(_ data: Data) -> Data { wrap(0x02, (data.first ?? 0) >= 0x80 ? Data([0]) + data : data) }

    private static func wrap(_ tag: UInt8, _ body: Data) -> Data {
        var length = body.count, bytes: [UInt8] = []
        while length > 0 { bytes.insert(UInt8(length & 0xff), at: 0); length >>= 8 }
        let size = body.count < 0x80 ? [UInt8(body.count)] : [0x80 | UInt8(bytes.count)] + bytes
        return Data([tag] + size) + body
    }
}

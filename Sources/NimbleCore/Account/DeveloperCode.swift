import CryptoKit
import Foundation

/// The app only knows a fingerprint of the code, so reading the app or its source never reveals it.
public enum DeveloperCode {
    public static func fingerprint(_ typed: String) -> String {
        let clean = typed.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return SHA256.hash(data: Data("nimble-developer:\(clean)".utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public static func isRight(_ typed: String, for fingerprint: String?) -> Bool {
        guard let fingerprint, !fingerprint.isEmpty else { return false }
        return self.fingerprint(typed) == fingerprint
    }
}

import Foundation

/// Quick checks before anything is sent. The server checks again.
public enum SignUpRules {
    public static let shortestPassword = 10
    public static let codeLength = 6

    public static func cleanEmail(_ text: String) -> String? {
        let email = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."), !parts[1].hasPrefix("."), !parts[1].hasSuffix("."),
              !email.contains(where: \.isWhitespace) else { return nil }
        return email
    }

    public static func problem(with password: String, email: String) -> String? {
        if password.count < shortestPassword { return "Use at least \(shortestPassword) characters." }
        if Set(password).count < 5 { return "That's too easy to guess." }
        let name = email.split(separator: "@").first.map { $0.lowercased() } ?? ""
        if name.count > 3, password.lowercased().contains(name) { return "Leave your email out of your password." }
        return nil
    }

    public static func cleanCode(_ text: String) -> String? {
        let digits = text.filter { $0.isASCII && $0.isNumber }
        return digits.count == codeLength ? digits : nil
    }
}

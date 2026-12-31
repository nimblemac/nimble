import Foundation

/// Spots email addresses, phone and ID numbers the person didn't say in their request.
enum PersonalInfo {
    /// Long jumbled codes in a link can carry anything, so they count too.
    private static let longestPlainCode = 40

    static func isUnsaid(in text: String, request: String) -> Bool {
        let said = request.lowercased(), saidDigits = digits(request)
        let emails = text.lowercased().matches(of: /[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}/).map { String($0.output) }
        if emails.contains(where: { !said.contains($0) }) { return true }
        let withoutDates = text.replacing(/\d{4}-\d{2}-\d{2}|\d{1,2}[\/.]\d{1,2}[\/.]\d{4}/, with: " x ")
        return withoutDates.matches(of: /\+?\d(?:[ ()\-]{0,2}\d){8,}/).contains { !saidDigits.contains(digits(String($0.output))) }
    }

    /// Ordinary search and result pages are fine. Logins, emails, phone numbers and long codes are not.
    static func isHidden(inAddress address: String, request: String) -> Bool {
        guard let parts = URLComponents(string: address), parts.user == nil, parts.password == nil else { return true }
        let tail = [parts.path, parts.query ?? "", parts.fragment ?? ""].joined(separator: " ")
        let all = "\(parts.host ?? "") \(tail)"
        if all.contains("@"), isUnsaid(in: all, request: request) { return true }
        if tail.contains(/\+\d{8,}/), isUnsaid(in: tail, request: request) { return true }
        return all.split { !$0.isLetter && !$0.isNumber }.contains { $0.count >= longestPlainCode }
    }

    private static func digits(_ text: String) -> String { text.filter(\.isNumber) }
}

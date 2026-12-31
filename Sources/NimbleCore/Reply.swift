/// What someone meant when asked "is this okay?".
public enum Reply: Equatable, Sendable {
    case yes, no, change(String), unclear

    private static let agree: Set<String> = ["yes", "yeah", "yep", "yup", "sure", "ok", "okay", "confirm", "ja", "japp"]
    private static let refuse: Set<String> = ["no", "nope", "nah", "stop", "cancel", "don't", "dont", "nej", "never"]
    private static let padding: Set<String> = ["please", "do", "it", "that", "go", "ahead", "book", "send", "click", "mind", "thanks", "tack"]

    public init(_ speech: String) {
        let words = speech.lowercased().replacing("’", with: "'").split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
        let isOnlyKnown = words.allSatisfy { Self.agree.union(Self.refuse).union(Self.padding).contains($0) }
        if isOnlyKnown, words.contains(where: Self.refuse.contains) { self = .no
        } else if isOnlyKnown, words.contains(where: Self.agree.contains) || ["go ahead", "do it"].contains(words.joined(separator: " ")) { self = .yes
        } else { self = words.count >= 2 ? .change(speech) : .unclear }
    }
}

/// Fields the AI must never fill in. The person types these.
public enum PrivateFields {
    private static let phrases = ["card number", "credit card", "debit card", "cardholder", "cvc", "cvv", "security code", "expiry",
                                  "expiration", "password", "passcode", "iban", "account number", "passport", "social security",
                                  "kortnummer", "lösenord", "säkerhetskod", "personnummer", "kontonummer", "bankid"]
    public static func contains(_ label: String) -> Bool { phrases.contains(where: label.lowercased().contains) }
}

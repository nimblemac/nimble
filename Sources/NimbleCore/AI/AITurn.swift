import Foundation

/// One step of the conversation.
public enum AITurn: Equatable, Sendable {
    case person(String, picture: Data?)
    case ai(String)

    public var hasPicture: Bool { if case .person(_, .some) = self { true } else { false } }
}

public struct AIAnswer: Equatable, Sendable {
    public let text: String
    public let tokens: Int
    public init(text: String, tokens: Int) { self.text = text; self.tokens = tokens }
}

/// What the AI is reminded of. Only the newest screen and picture are ever sent, because old ones cost a lot and are out of date.
public struct AIMemory: Equatable, Sendable {
    private static let turnsKept = 6
    private static let noteLength = 600
    public private(set) var turns: [AITurn] = []
    public init() {}

    public func asking(_ note: String, screen: String, picture: Data?) -> [AITurn] {
        turns + [.person(screen.isEmpty ? note : "\(note)\n\(screen)", picture: picture)]
    }

    public func adding(_ note: String, answer: String) -> AIMemory {
        var next = AIMemory()
        next.turns = Array((turns + [.person(String(note.prefix(Self.noteLength)), picture: nil), .ai(answer)]).suffix(Self.turnsKept))
        return next
    }
}

extension [AITurn] {
    /// The whole conversation as one message, for an AI that starts fresh each time.
    public var asOneMessage: (text: String, picture: Data?) {
        guard case .person(let now, let picture)? = last else { return ("", nil) }
        let earlier = dropLast().map { turn in
            switch turn { case .person(let text, _): "Message: \(text)"; case .ai(let text): "You replied: \(text)" }
        }
        return (earlier.isEmpty ? now : "Earlier:\n\(earlier.joined(separator: "\n"))\n\nNow:\n\(now)", picture)
    }
}

/// Decides what happens before an action. The person is only asked about paying and personal details.
/// Anything else either runs, or is refused with a reason the AI can work around.
public struct RiskPolicy: Sendable {
    public enum Verdict: Equatable, Sendable { case go, ask, refuse(String) }
    /// Links lead somewhere and choices only tick a box. Neither pays by itself.
    public enum Control: Sendable { case button, link, choice }

    private let frontmostBundleID: String?
    private let isFromAI: Bool
    private let isReturnHarmless: Bool
    private let asksEveryTime: Bool
    private let control: Control
    /// What the person actually said.
    private let request: String

    private static let longestLinkName = 5
    private static let longestSendName = 4

    public init(frontmostBundleID: String?, isFromAI: Bool = false, isReturnHarmless: Bool = false, asksEveryTime: Bool = false,
                control: Control = .button, request: String = "") {
        self.frontmostBundleID = frontmostBundleID
        self.isFromAI = isFromAI
        self.isReturnHarmless = isReturnHarmless
        self.asksEveryTime = asksEveryTime
        self.control = control
        self.request = request
    }

    public func verdict(_ command: Command) -> Verdict {
        let verdict = usualVerdict(command)
        if verdict == .go, isFromAI, asksEveryTime, Self.changesSomething(command) { return .ask }
        return verdict
    }

    public func needsConfirmation(_ command: Command) -> Bool { verdict(command) == .ask }

    /// An earlier yes never carries over to money.
    public func mustAskEveryTime(_ command: Command) -> Bool {
        if isFromAI && asksEveryTime { return true }
        guard let label = Self.label(command) else { return false }
        return !Set(Self.words(label)).isDisjoint(with: RiskWords.pay.union(RiskWords.finish))
    }

    private func usualVerdict(_ command: Command) -> Verdict {
        if let label = Self.label(command) { return clicking(label) }
        guard isFromAI else { return .go }
        switch command {
        case .press(let combo): return pressing(combo)
        case .type(let text), .fill(_, let text): return typing(text)
        case .choose(_, let text): return isCommandApp || Self.pressesThings(text) ? typing(text) : .go
        case .openURL(let address): return PersonalInfo.isHidden(inAddress: address, request: request) ? .ask : .go
        case .searchWeb(let query): return PersonalInfo.isUnsaid(in: query, request: request) ? .ask : .go
        default: return .go
        }
    }

    private func clicking(_ label: String) -> Verdict {
        let words = Self.words(label), set = Set(words)
        if paysOrBooks(words) { return .ask }
        guard isFromAI else { return .go }
        if words.isEmpty { return .refuse("That control has no name. Say in text what it is, or pick another.") }
        guard control != .choice, words.count <= Self.longestSendName else { return .go }
        if !set.isDisjoint(with: RiskWords.delete) { return ifAsked(RiskWords.askedToDelete, Self.notAskedToDelete) }
        if control == .button, !set.isDisjoint(with: RiskWords.send) { return ifAsked(RiskWords.askedToSend, Self.notAskedToSend) }
        return .go
    }

    private func paysOrBooks(_ words: [String]) -> Bool {
        let set = Set(words)
        // "Order by price" and "Order history" don't order anything.
        let isBrowsing = !set.isDisjoint(with: RiskWords.browsing)
        let pays = !(isBrowsing ? set.subtracting(["order"]) : set).isDisjoint(with: RiskWords.pay)
        switch control {
        case .choice: return false
        case .link: return pays && words.count <= Self.longestLinkName
        case .button: return pays || (!isBrowsing && !set.isDisjoint(with: RiskWords.book.union(RiskWords.finish)))
        }
    }

    /// The AI could be misled by a page, so keys that send, delete or run things need the person's own words behind them.
    private func pressing(_ combo: KeyCombo) -> Verdict {
        if isCommandApp { return ifAsked(RiskWords.askedToRun, Self.notAskedToRun) }
        if combo.modifiers.contains(.control) { return .refuse("Don't use control keys. Click the control instead.") }
        if combo.modifiers.contains(.command), combo.key == "v" {
            return ifAsked(["paste", "klistra"], "The person didn't ask you to paste. Type the text instead.")
        }
        if ["return", "enter", "\r", "\n"].contains(combo.key) {
            let isSafe = isReturnHarmless && !isMessaging && !combo.modifiers.contains(.command)
            return isSafe ? .go : ifAsked(RiskWords.askedToSend, Self.notAskedToSend)
        }
        if combo.key == "delete" && (!isReturnHarmless || combo.modifiers.contains(.command)) {
            return ifAsked(RiskWords.askedToDelete, Self.notAskedToDelete)
        }
        return .go
    }

    private func typing(_ text: String) -> Verdict {
        if isCommandApp, ifAsked(RiskWords.askedToRun, Self.notAskedToRun) != .go { return .refuse(Self.notAskedToRun) }
        if Self.pressesThings(text) { return .refuse("Type only words. Use press for keys.") }
        if text.contains(where: \.isNewline), isMessaging || !isReturnHarmless,
           ifAsked(RiskWords.askedToSend, Self.notAskedToSend) != .go { return .refuse(Self.notAskedToSend) }
        return PersonalInfo.isUnsaid(in: text, request: request) ? .ask : .go
    }

    private static let notAskedToSend = "The person didn't ask you to send or post anything. Click a button instead, or tell them what to say if they want it sent."
    private static let notAskedToDelete = "The person didn't ask you to delete anything. Leave it alone."
    private static let notAskedToRun = "The person didn't ask you to run commands. Leave this app alone."

    private func ifAsked(_ wanted: Set<String>, _ reason: String) -> Verdict {
        Set(Self.words(request)).isDisjoint(with: wanted) ? .refuse(reason) : .go
    }

    /// A tab moves to the next button, and a lone space presses it.
    private static func pressesThings(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.properties.generalCategory == .control && $0 != "\n" && $0 != "\r" }
            || (!text.isEmpty && text.allSatisfy(\.isWhitespace))
    }

    private static func label(_ command: Command) -> String? {
        switch command {
        case .click(let label), .clickAt(_, _, let label), .drag(_, _, let label): label
        default: nil
        }
    }

    private static func changesSomething(_ command: Command) -> Bool {
        switch command {
        case .click, .clickNumber, .clickAt, .drag, .fill, .choose, .type, .press, .openURL, .searchWeb: true
        default: false
        }
    }

    /// A number counts as a name, so picking "10" from a list is not a mystery button.
    private static func words(_ label: String) -> [String] {
        label.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private var isCommandApp: Bool { frontmostBundleID.map(RiskWords.commandApps.contains) ?? false }
    private var isMessaging: Bool { frontmostBundleID.map(RiskWords.messagingApps.contains) ?? false }
}

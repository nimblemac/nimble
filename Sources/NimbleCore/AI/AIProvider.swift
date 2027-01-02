import Foundation

/// Where the thinking happens: on this Mac, or with a service that belongs to the customer.
public enum AIProvider: String, Codable, CaseIterable, Sendable {
    case chatGPT, claude, openAI, gemini, custom
    /// The Claude app signed in on this Mac. Developer mode only.
    case claudeCode
    /// The AI Nimble downloads once. It runs on this Mac, with nothing to connect.
    case nimble

    public var name: String {
        switch self {
        case .chatGPT: "ChatGPT"
        case .claude: "Claude"
        case .claudeCode: "Your Claude"
        case .openAI: "OpenAI"
        case .gemini: "Gemini"
        case .custom: "Another AI"
        case .nimble: "Nimble’s AI"
        }
    }

    public var usesKey: Bool { self != .chatGPT && self != .claudeCode && self != .nimble }

    /// Claude is offered only in developer mode. A key someone connected earlier keeps working.
    public static func keyChoices(isDeveloper: Bool) -> [AIProvider] {
        [.openAI, .gemini] + (isDeveloper ? [.claude] : []) + [.custom]
    }

    public var keyPage: URL? {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/keys")
        case .openAI: URL(string: "https://platform.openai.com/api-keys")
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .chatGPT, .custom, .claudeCode, .nimble: nil
        }
    }

    public var defaultBase: URL? {
        switch self {
        case .chatGPT, .openAI: URL(string: "https://api.openai.com/v1")
        case .claude, .claudeCode: URL(string: "https://api.anthropic.com/v1")
        case .gemini: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai")
        case .nimble: URL(string: "http://127.0.0.1/v1") // The real port is new each time it starts.
        case .custom: nil
        }
    }

    /// Tried in order against the models the account really has.
    var preferredModels: [String] {
        switch self {
        case .chatGPT, .openAI: ["gpt-6.2-sol", "gpt-6.1-sol"]
        case .claude: ["claude-sonnet-5-6", "claude-sonnet-5-5", "claude-sonnet-5"]
        case .gemini: ["gemini-3.8-flash", "gemini-3.7-flash", "gemini-3.6-flash"]
        case .claudeCode: ["sonnet"]
        case .custom, .nimble: []
        }
    }

    public func pickModel(from available: [AIModel]) -> String? {
        let ids = available.map(\.id)
        if let match = preferredModels.first(where: ids.contains) { return match }
        let family = switch self { case .claude: "sonnet"; case .gemini: "flash"; default: "gpt" }
        return ids.first { $0.contains(family) } ?? ids.first
    }
}

public struct AIModel: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

/// What is saved about a connection. The key or token itself is saved only by Vault, encrypted.
public struct AIConnection: Codable, Equatable, Sendable {
    public let provider: AIProvider
    public let base: URL
    public let model: String
    public init(provider: AIProvider, base: URL, model: String) {
        self.provider = provider
        self.base = base
        self.model = model
    }
    public func using(model: String) -> AIConnection { .init(provider: provider, base: base, model: model) }

    /// Keys only travel encrypted. Plain http is allowed for an AI running on this same Mac.
    public static func checkedBase(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: "/")))
        guard let url = URL(string: trimmed), let host = url.host(), !host.isEmpty, url.user() == nil,
              url.query() == nil, url.fragment() == nil else { return nil }
        let isLocal = ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host)
        return url.scheme == "https" || (url.scheme == "http" && isLocal) ? url : nil
    }
}

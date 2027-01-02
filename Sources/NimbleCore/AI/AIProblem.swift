import Foundation

/// Everything that can go wrong, in words a person can act on.
public enum AIProblem: LocalizedError, Equatable, Sendable {
    case notConnected, badKey, signInAgain, noCredit, planLimit, planNotEligible, tooFast, busy, tooSlow, offline
    case claudeMissing, claudeSignedOut
    case localMissing, localStopped
    case modelMissing, pictureNotSupported, declined, unreadable, failed(Int)

    public var errorDescription: String? {
        switch self {
        case .notConnected: "Connect an AI first."
        case .badKey: "Your AI key was refused. Check it in Settings."
        case .signInAgain: "Sign in to ChatGPT again."
        case .claudeMissing: "I can't find Claude Code on this Mac."
        case .localMissing: "Nimble’s AI isn’t on this Mac yet. Download it in Settings."
        case .localStopped: "Nimble’s AI couldn’t start. Close a few apps and try again."
        case .claudeSignedOut: "Sign in to Claude Code on this Mac again."
        case .noCredit: "Your AI account is out of credit."
        case .planLimit: "You've reached your ChatGPT plan's limit for now."
        case .planNotEligible: "This ChatGPT account can't be used with Nimble. Try an API key."
        case .tooFast: "Your AI account is getting too many requests. Wait a minute."
        case .busy: "Your AI service is busy. Try again in a moment."
        case .tooSlow: "Your AI didn't answer in time. Check your internet."
        case .offline: "You're offline."
        case .modelMissing: "That AI model isn't available to you. Pick another in Settings."
        case .pictureNotSupported: "This AI model can't look at pictures. Pick another in Settings."
        case .declined: "Your AI declined that request."
        case .unreadable: "Your AI's answer didn't make sense. Try again."
        case .failed(let code): "Your AI service had a problem (\(code))."
        }
    }

    public var needsSetup: Bool { [.notConnected, .badKey, .signInAgain, .planNotEligible, .modelMissing, .claudeMissing, .claudeSignedOut, .localMissing].contains(self) }
    var isWorthRetrying: Bool { self == .busy }

    static func from(status: Int, body: Data, provider: AIProvider) -> AIProblem {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let error = json?["error"] as? [String: Any]
        return from(code: error?["code"] as? String ?? error?["type"] as? String ?? "", status: status, provider: provider)
    }

    static func from(code: String, status: Int, provider: AIProvider) -> AIProblem {
        switch code {
        case "subscription_sharing_usage_limit_exceeded": return .planLimit
        case "subscription_sharing_user_not_eligible", "chatpass_v2_scope_not_authorized",
             "chatpass_v2_invalid_authorization_context", "subscription_sharing_route_not_supported": return .planNotEligible
        case "subscription_sharing_usage_unavailable", "subscription_sharing_user_unavailable": return .busy
        case "subscription_sharing_invalid_user": return .signInAgain
        case "insufficient_quota", "billing_error": return .noCredit
        case "model_not_found": return .modelMissing
        default: break
        }
        switch status {
        case 401: return provider == .chatGPT ? .signInAgain : .badKey
        case 402: return .noCredit
        case 403: return provider == .chatGPT ? .planNotEligible : .badKey
        case 404: return .modelMissing
        case 429: return .tooFast
        case 408, 504: return .tooSlow
        case 500, 502, 503, 529: return .busy
        default: return .failed(status)
        }
    }
}

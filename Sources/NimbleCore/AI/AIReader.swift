import Foundation

/// Reads what each service sends back. Half-finished answers count as failures, never as plans.
public enum AIReader {
    private typealias JSON = [String: Any]

    public static func answer(_ data: Data, status: Int, provider: AIProvider) throws -> AIAnswer {
        guard status == 200 else { throw AIProblem.from(status: status, body: data, provider: provider) }
        switch provider {
        case .claude: return try claude(data)
        case .chatGPT, .openAI: return try stream(data, provider)
        case .gemini, .custom, .nimble: return try chat(data)
        case .claudeCode: throw AIProblem.notConnected
        }
    }

    public static func models(_ data: Data, status: Int, provider: AIProvider) throws -> [AIModel] {
        guard status == 200 else { throw AIProblem.from(status: status, body: data, provider: provider) }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? JSON else { throw AIProblem.unreadable }
        if let plan = json["models"] as? [JSON] {
            return plan.filter { $0["visibility"] as? String == "list" }.compactMap { item in
                (item["slug"] as? String).map { AIModel(id: $0, name: item["display_name"] as? String ?? $0) }
            }
        }
        return (json["data"] as? [JSON] ?? []).compactMap { item in
            (item["id"] as? String).map { id in
                let short = id.hasPrefix("models/") ? String(id.dropFirst(7)) : id
                return AIModel(id: short, name: item["display_name"] as? String ?? short)
            }
        }
    }

    private static func claude(_ data: Data) throws -> AIAnswer {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? JSON,
              let blocks = json["content"] as? [JSON] else { throw AIProblem.unreadable }
        switch json["stop_reason"] as? String {
        case "refusal": throw AIProblem.declined
        case "end_turn", "stop_sequence": break
        default: throw AIProblem.unreadable
        }
        let text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
        let usage = json["usage"] as? JSON ?? [:]
        let tokens = ["input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"]
            .reduce(0) { $0 + (usage[$1] as? Int ?? 0) }
        return AIAnswer(text: text, tokens: tokens)
    }

    private static func chat(_ data: Data) throws -> AIAnswer {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? JSON,
              let choice = (json["choices"] as? [JSON])?.first,
              let text = (choice["message"] as? JSON)?["content"] as? String,
              choice["finish_reason"] as? String != "length" else { throw AIProblem.unreadable }
        return AIAnswer(text: text, tokens: (json["usage"] as? JSON)?["total_tokens"] as? Int ?? 0)
    }

    /// Only `response.completed` means it really finished.
    private static func stream(_ data: Data, _ provider: AIProvider) throws -> AIAnswer {
        var text = ""
        for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) where line.hasPrefix("data:") {
            guard let event = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8)) as? JSON else { continue }
            let response = event["response"] as? JSON
            switch event["type"] as? String {
            case "response.output_text.delta": text += event["delta"] as? String ?? ""
            case "response.refusal.done": throw AIProblem.declined
            case "response.completed":
                let usage = response?["usage"] as? JSON
                return AIAnswer(text: text, tokens: usage?["total_tokens"] as? Int ?? 0)
            case "response.failed", "error":
                let error = response?["error"] as? JSON ?? event["error"] as? JSON ?? event
                throw AIProblem.from(code: error["code"] as? String ?? "", status: 500, provider: provider)
            case "response.incomplete": throw AIProblem.unreadable
            default: continue
            }
        }
        throw AIProblem.unreadable
    }
}

import Foundation

/// Turns a conversation into the request each service expects, and reads its answer back.
public enum AIWire {
    typealias JSON = [String: Any]
    /// What the answer has to look like.
    public enum Shape: Sendable { case plan, mail }
    private static let maxTokens = 8000
    private static let patience: TimeInterval = 30
    /// Nothing else is waiting on this Mac's own AI, and a full screen takes an older Mac a while.
    private static let localPatience: TimeInterval = 120
    private static let localTokens = 900

    public static func request(_ connection: AIConnection, secret: String, instructions: String, turns: [AITurn],
                               isFast: Bool = true, shape: Shape = .plan) throws -> URLRequest {
        let path: String, body: JSON
        switch connection.provider {
        case .claude: (path, body) = ("messages", claude(connection, instructions, turns, isFast))
        case .chatGPT, .openAI: (path, body) = ("responses", responses(connection, instructions, turns, isFast))
        case .claudeCode: throw AIProblem.notConnected // Never goes over the web from here.
        case .gemini, .custom, .nimble: (path, body) = ("chat/completions", chat(connection, instructions, turns, isFast, shape))
        }
        var request = authorized(connection.base.appending(path: path), connection.provider, secret)
        request.httpMethod = "POST"
        if connection.provider == .nimble { request.timeoutInterval = localPatience }
        let text = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        request.httpBody = connection.provider == .nimble ? inOrder(text, shape) : text
        return request
    }

    public static func modelsRequest(_ provider: AIProvider, base: URL, secret: String) -> URLRequest {
        authorized(base.appending(path: "models"), provider, secret)
    }

    private static func authorized(_ url: URL, _ provider: AIProvider, _ secret: String) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: patience)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if provider == .claude {
            request.setValue(secret, forHTTPHeaderField: "x-api-key")
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        } else if !secret.isEmpty {
            request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    /// JSONSerialization can't keep an order, so the format goes in afterwards. The spot is random, so nothing on a screen can pretend to be it.
    private static let formatSpot = "format-\(UUID().uuidString)"
    private static func inOrder(_ body: Data, _ shape: Shape) -> Data {
        Data(String(decoding: body, as: UTF8.self).replacing("\"\(formatSpot)\"", with: shape == .mail ? PlanFormat.mail : PlanFormat.plan).utf8)
    }

    // MARK: Claude

    private static func claude(_ connection: AIConnection, _ instructions: String, _ turns: [AITurn], _ isFast: Bool) -> JSON {
        let system: [JSON] = [["type": "text", "text": instructions, "cache_control": ["type": "ephemeral"]]]
        var body: JSON = ["model": connection.model, "max_tokens": maxTokens, "system": system, "fallbacks": "default",
                          "messages": turns.map { turn -> JSON in
            switch turn {
            case .person(let text, let picture):
                let image: [JSON] = picture.map {
                    [["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": $0.base64EncodedString()]]]
                } ?? []
                return ["role": "user", "content": image + [["type": "text", "text": text]]]
            case .ai(let text): return ["role": "assistant", "content": [["type": "text", "text": text]]]
            }
        }]
        if isFast { body["output_config"] = ["effort": "low"] }
        return body
    }

    // MARK: ChatGPT and OpenAI

    private static func responses(_ connection: AIConnection, _ instructions: String, _ turns: [AITurn], _ isFast: Bool) -> JSON {
        var body: JSON = ["model": connection.model, "instructions": instructions, "store": false, "stream": true,
                          "input": turns.map { turn -> JSON in
            switch turn {
            case .person(let text, let picture):
                let image: [JSON] = picture.map { [["type": "input_image", "image_url": dataURL($0)]] } ?? []
                return ["role": "user", "content": image + [["type": "input_text", "text": text]]]
            case .ai(let text): return ["role": "assistant", "content": text]
            }
        }]
        if isFast { body["reasoning"] = ["effort": "low"] }
        return body
    }

    // MARK: Everyone else

    private static func chat(_ connection: AIConnection, _ instructions: String, _ turns: [AITurn], _ isFast: Bool, _ shape: Shape) -> JSON {
        let messages: [JSON] = [["role": "system", "content": instructions]] + turns.map { turn in
            switch turn {
            case .person(let text, nil): ["role": "user", "content": text]
            case .person(let text, let picture?):
                ["role": "user", "content": [["type": "image_url", "image_url": ["url": dataURL(picture)]], ["type": "text", "text": text]]]
            case .ai(let text): ["role": "assistant", "content": text]
            }
        }
        var body: JSON = ["model": connection.model, "messages": messages]
        if connection.provider == .nimble {
            body["temperature"] = 0.2
            body["max_tokens"] = localTokens
            body["chat_template_kwargs"] = ["enable_thinking": false] // Thinking took four times as long and wasn't more often right.
            body["response_format"] = ["type": "json_schema", "json_schema": ["name": "plan", "strict": true, "schema": formatSpot] as JSON]
        }
        if isFast && connection.provider == .gemini { body["reasoning_effort"] = "low" }
        return body
    }

    private static func dataURL(_ jpeg: Data) -> String { "data:image/jpeg;base64,\(jpeg.base64EncodedString())" }
}

import Foundation
import Testing
@testable import NimbleCore

private func body(_ request: URLRequest) throws -> [String: Any] {
    let data = try #require(request.httpBody)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}
private func connection(_ provider: AIProvider) -> AIConnection {
    .init(provider: provider, base: provider.defaultBase ?? URL(string: "http://127.0.0.1:11434/v1")!, model: "m")
}

@Test func claudeRequestCachesOnlyTheRules() throws {
    let request = try AIWire.request(connection(.claude), secret: "k", instructions: "rules",
                                     turns: [.person("hi", picture: nil), .ai("{}"), .person("see", picture: Data([1]))])
    #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
    #expect(request.value(forHTTPHeaderField: "x-api-key") == "k")
    #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    let json = try body(request)
    let messages = try #require(json["messages"] as? [[String: Any]])
    #expect((json["output_config"] as? [String: String]) == ["effort": "low"])
    let own = try #require(messages[1]["content"] as? [[String: Any]])
    #expect(own.count == 1 && own[0]["text"] as? String == "{}")
    #expect((messages[2]["content"] as? [[String: Any]])?.first?["type"] as? String == "image")
}

@Test func chatGPTRequestSendsOnlyWhatThePlanRouteAccepts() throws {
    let request = try AIWire.request(connection(.chatGPT), secret: "t", instructions: "rules",
                                     turns: [.person("hi", picture: Data([1])), .ai("{}")])
    let json = try body(request)
    #expect(request.url?.absoluteString == "https://api.openai.com/v1/responses")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer t")
    #expect(json["store"] as? Bool == false && json["stream"] as? Bool == true)
    #expect(Set(json.keys) == ["model", "instructions", "store", "stream", "input", "reasoning"])
    let first = try #require((json["input"] as? [[String: Any]])?.first?["content"] as? [[String: Any]])
    #expect(first[0]["image_url"] as? String == "data:image/jpeg;base64,AQ==")
}

@Test func localAIGetsNoEmptyKeyHeader() throws {
    let request = try AIWire.request(connection(.custom), secret: "", instructions: "r", turns: [.person("hi", picture: nil)])
    #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    #expect(request.url?.path() == "/v1/chat/completions")
}

@Test func streamCountsOnlyWhenCompleted() throws {
    let part = "event: x\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"{\\\"a\\\":\"}\n\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"1}\"}\n\n"
    let end = "data: {\"type\":\"response.completed\",\"response\":{\"usage\":{\"total_tokens\":9}}}\n\n"
    let answer = try AIReader.answer(Data((part + end).utf8), status: 200, provider: .chatGPT)
    #expect(answer.text == "{\"a\":1}" && answer.tokens == 9)
    #expect(throws: AIProblem.unreadable) { try AIReader.answer(Data(part.utf8), status: 200, provider: .chatGPT) }
}

@Test func planLimitArrivingMidStreamIsRecognised() {
    let text = #"data: {"type":"response.failed","response":{"error":{"code":"subscription_sharing_usage_limit_exceeded"}}}"#
    #expect(throws: AIProblem.planLimit) { try AIReader.answer(Data(text.utf8), status: 200, provider: .chatGPT) }
}

@Test(arguments: [("refusal", AIProblem.declined), ("max_tokens", .unreadable), ("schema_enforcement_failed", .unreadable)])
func unfinishedClaudeAnswersNeverBecomePlans(reason: String, problem: AIProblem) {
    let data = Data(#"{"stop_reason":"\#(reason)","content":[{"type":"text","text":"{\"say\":"}]}"#.utf8)
    #expect(throws: problem) { try AIReader.answer(data, status: 200, provider: .claude) }
}

@Test func errorsBecomePlainAdvice() {
    let quota = Data(#"{"error":{"code":"insufficient_quota"}}"#.utf8)
    #expect(AIProblem.from(status: 429, body: quota, provider: .openAI) == .noCredit)
    #expect(AIProblem.from(status: 429, body: Data(), provider: .openAI) == .tooFast)
    #expect(AIProblem.from(status: 401, body: Data(), provider: .claude) == .badKey)
    #expect(AIProblem.from(status: 401, body: Data(), provider: .chatGPT) == .signInAgain)
    #expect(AIProblem.from(status: 529, body: Data(), provider: .claude) == .busy)
}

@Test func readsBothKindsOfModelListAndPicksAFastOne() throws {
    let plan = Data(#"{"models":[{"slug":"a","display_name":"A","visibility":"list"},{"slug":"b","visibility":"hide"}]}"#.utf8)
    #expect(try AIReader.models(plan, status: 200, provider: .chatGPT) == [AIModel(id: "a", name: "A")])
    let google = Data(#"{"data":[{"id":"models/gemini-3-pro"},{"id":"models/gemini-3.8-flash"}]}"#.utf8)
    #expect(AIProvider.gemini.pickModel(from: try AIReader.models(google, status: 200, provider: .gemini)) == "gemini-3.8-flash")
    #expect(AIProvider.claude.pickModel(from: []) == nil)
}

@Test(arguments: [("https://x.ai/v1/", true), ("http://127.0.0.1:11434/v1", true), ("http://localhost:1", true),
                  ("http://evil.com", false), ("file:///etc", false), ("https://a:b@c.com", false), ("http://localhost.evil.com", false), ("", false)])
func keysOnlyTravelEncryptedOrStayOnThisMac(text: String, isAllowed: Bool) {
    #expect((AIConnection.checkedBase(text) != nil) == isAllowed)
}

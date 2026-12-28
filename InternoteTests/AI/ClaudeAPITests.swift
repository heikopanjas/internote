import Foundation
import Testing

@testable import Internote

struct ClaudeAPITests {
    let api = ClaudeAPI()

    /// In the documented shape, cut down to two models.
    static let list = """
        {"data": [
          {"type": "model", "id": "claude-opus-5-6", "display_name": "Claude Opus 5.6", "lifecycle": "active", "max_tokens": 128000,
           "capabilities": {"batch": {"supported": true}, "effort": {"supported": true, "low": {"supported": true}, "medium": {"supported": true},
             "high": {"supported": true}, "xhigh": {"supported": true}, "max": {"supported": false}, "future": {"supported": true}}}},
          {"type": "model", "id": "claude-haiku-4-5", "display_name": "Claude Haiku 4.5", "capabilities": {"effort": {"supported": false, "low": {"supported": false}, "xhigh": null}}},
          {"type": "model", "id": "claude-old", "display_name": "Claude Old", "capabilities": null}
        ], "first_id": "claude-opus-5-6", "has_more": false, "last_id": "claude-old"}
        """

    @Test func theModelListIsAskedForWithTheKey() {
        let request = self.api.modelsRequest(apiKey: "sk-ant-test")
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/models?limit=1000")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-ant-test")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        #expect(request.timeoutInterval == 30)
    }

    @Test func modelsComeWithTheEffortsTheyAccept() throws {
        let models = try self.api.models(from: Data(Self.list.utf8))
        #expect(models.map(\.id) == ["claude-opus-5-6", "claude-haiku-4-5", "claude-old"])
        #expect(models.map(\.name) == ["Claude Opus 5.6", "Claude Haiku 4.5", "Claude Old"])
        #expect(models.map(\.efforts) == [[.low, .medium, .high, .extraHigh], [], []])
        #expect(self.api.defaultModel == "claude-sonnet-5-6")
    }

    @Test(arguments: ["", "<html>", "{}", "{\"data\": [{\"id\": 1}]}"])
    func anAnswerThatIsNoListIsUnusable(body: String) {
        #expect(throws: AIError.unusableResponse) { try self.api.models(from: Data(body.utf8)) }
    }

    @Test func aSubscriptionTokenIsNoKey() {
        #expect(self.api.problem(withKey: "sk-ant-oat01-abc") == .subscriptionTokenNotSupported)
        #expect(self.api.problem(withKey: "sk-ant-api03-abc") == nil)
    }

    @Test(arguments: [
        ("authentication_error", 401, AIError.rejectedAPIKey), ("permission_error", 403, .notAllowed), ("billing_error", 402, .usageLimitReached),
        ("rate_limit_error", 429, .rateLimited(retryAfter: 12)), ("overloaded_error", 529, .temporarilyUnavailable), ("api_error", 500, .temporarilyUnavailable),
        ("timeout_error", 504, .temporarilyUnavailable), ("invalid_request_error", 400, .requestFailed), ("future_error", 401, .rejectedAPIKey)
    ])
    func theErrorsTypeDecides(type: String, status: Int, error: AIError) {
        let body = Data("{\"type\": \"error\", \"error\": {\"type\": \"\(type)\", \"message\": \"Not read\"}}".utf8)
        #expect(self.api.error(status: status, body: body, retryAfter: "12") == error)
    }

    static func query(_ effort: ReasoningEffort? = nil, model: String = "claude-sonnet-5-6") -> AIQuery {
        return AIQuery(message: "Was fehlt?", attachments: [AIAttachment(title: "Einkauf", text: "- [ ] Milch")], choice: ModelChoice(provider: .claude, model: model, effort: effort))
    }

    @Test func aQuestionIsAskedOfTheChosenModel() throws {
        let request = self.api.answerRequest(for: Self.query(), after: [], apiKey: "sk-ant-test")
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-ant-test")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.value(forHTTPHeaderField: "content-type") == "application/json")
        #expect(request.timeoutInterval == 600)
        let data = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(body.keys) == ["model", "max_tokens", "stream", "system", "messages"])
        #expect(body["model"] as? String == "claude-sonnet-5-6")
        #expect(body["max_tokens"] as? Int == 64_000)
        #expect(body["stream"] as? Bool == true)
        #expect(body["system"] as? String == AIQuery.instructions)
        #expect(body["messages"] as? [[String: String]] == [["role": "user", "content": Self.query().input]])
    }

    @Test func aChosenEffortIsSent() throws {
        let data = try #require(self.api.answerRequest(for: Self.query(.extraHigh), after: [], apiKey: "").httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["output_config"] as? [String: String] == ["effort": "xhigh"])
    }

    @Test(arguments: [
        ("refusal", AIError.refused), ("max_tokens", .answerCutOff), ("model_context_window_exceeded", .answerCutOff), ("pause_turn", .unusableResponse)
    ])
    func anAnswerThatStopsEarlySaysWhy(reason: String, error: AIError) {
        let event = Data("{\"type\": \"message_delta\", \"delta\": {\"stop_reason\": \"\(reason)\"}}".utf8)
        #expect(throws: error) { try self.api.event(from: event) }
    }

    @Test func eventsAreRead() throws {
        #expect(
            try self.api.event(from: Data("{\"type\": \"message_delta\", \"delta\": {\"stop_reason\": \"end_turn\"}, \"usage\": {\"output_tokens\": 15}}".utf8))
                == .completed(TokenUsage(inputTokens: nil, outputTokens: 15)))
        #expect(try self.api.event(from: Data("{\"type\": \"message_delta\", \"delta\": {}}".utf8)) == .ignored)
        #expect(try self.api.event(from: Data("{\"type\": \"future_event\"}".utf8)) == .ignored)
        #expect(throws: AIError.temporarilyUnavailable) { try self.api.event(from: Data("{\"type\": \"error\", \"error\": {\"type\": \"overloaded_error\"}}".utf8)) }
        #expect(throws: AIError.temporarilyUnavailable) { try self.api.event(from: Data("{\"type\": \"error\", \"error\": {\"type\": \"future_error\"}}".utf8)) }
        #expect(throws: AIError.unusableResponse) { try self.api.event(from: Data("no json".utf8)) }
    }
}

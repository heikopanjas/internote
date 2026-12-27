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
}

import Foundation
import Testing

@testable import Internote

struct OpenAIAPITests {
    let api = OpenAIAPI()

    static func list(_ models: [(String, Int)]) -> Data {
        let data = models.map { "{\"id\": \"\($0.0)\", \"object\": \"model\", \"created\": \($0.1), \"owned_by\": \"openai\", \"shutdown_date\": null}" }
        return Data("{\"object\": \"list\", \"data\": [\(data.joined(separator: ","))], \"has_more\": false}".utf8)
    }

    @Test func theModelListIsAskedForWithTheKey() {
        let request = self.api.modelsRequest(apiKey: "sk-test")
        #expect(request.url?.absoluteString == "https://api.openai.com/v1/models")
        #expect(request.value(forHTTPHeaderField: "authorization") == "Bearer sk-test")
        #expect(self.api.problem(withKey: "sk-test") == nil)
    }

    @Test func theListHasModelsForConversationsNewestFirst() throws {
        let data = Self.list([
            ("gpt-5.5-2026-04-23", 5), ("gpt-6.2-sol", 9), ("gpt-image-2.6-flare", 10), ("gpt-5.5", 5), ("gpt-6.3-astra", 11), ("gpt-9-2027-01-01", 12), ("whisper-1", 1)
        ])
        let models = try self.api.models(from: data)
        #expect(models.map(\.id) == ["gpt-9-2027-01-01", "gpt-6.3-astra", "gpt-6.2-sol", "gpt-5.5"])
        #expect(models.map(\.name) == models.map(\.id))
        #expect(models.map { $0.efforts.count } == [0, 5, 5, 5])
        #expect(throws: AIError.unusableResponse) { try self.api.models(from: Data()) }
    }

    @Test(arguments: [
        ("gpt-6.3-astra", true), ("gpt-6-luna", true), ("gpt-12", true), ("gpt-4.1", true), ("gpt-4o-mini", true), ("o3", true), ("gpt-4", false), ("gpt-3.5-turbo", false),
        ("gpt-5.4-pro", false), ("gpt-5.3-codex", false), ("gpt-6.2-cyber", false), ("gpt-live-1.2", false), ("gpt-realtime-2.1", false), ("gpt-4o-transcribe", false),
        ("gpt-oss-120b", false), ("chat-latest", false), ("text-embedding-3-large", false), ("omni-moderation-latest", false)
    ])
    func modelsForSomethingElseAreLeftOut(id: String, isListed: Bool) {
        #expect(OpenAIAPI.isForConversations(id) == isListed)
    }

    @Test func aModelsPageSaysWhichEffortsItAccepts() {
        #expect(OpenAIAPI.efforts(of: "gpt-6.3-astra") == [.low, .medium, .high, .extraHigh, .maximum])
        #expect(OpenAIAPI.efforts(of: "gpt-6-luna") == ReasoningEffort.allCases)
        #expect(OpenAIAPI.efforts(of: "gpt-5.5-2026-04-23") == [.off, .low, .medium, .high, .extraHigh])
        #expect(OpenAIAPI.efforts(of: "gpt-7").isEmpty == true)
        #expect(OpenAIAPI.efforts(of: self.api.defaultModel).isEmpty == false)
    }

    @Test(arguments: [
        (429, "{\"error\": {\"type\": \"insufficient_quota\", \"code\": \"credit_balance_exhausted\"}}", AIError.usageLimitReached),
        (429, "{\"error\": {\"type\": null, \"code\": \"project_spend_limit_exceeded\"}}", .usageLimitReached),
        (429, "{\"error\": {\"type\": \"rate_limit_error\", \"code\": \"slow_down\"}}", .rateLimited(retryAfter: 3)), (401, "{\"error\": {}}", .rejectedAPIKey),
        (503, "", .temporarilyUnavailable)
    ])
    func aSpentLimitIsNotTooManyRequests(status: Int, body: String, error: AIError) {
        #expect(self.api.error(status: status, body: Data(body.utf8), retryAfter: "3") == error)
    }

    @Test func aQuestionIsNeverStored() throws {
        let query = AIQuery(message: "Hello", attachments: [], choice: ModelChoice(provider: .openAI, model: "gpt-6.2-sol", effort: .maximum))
        let request = self.api.answerRequest(for: query, after: [], apiKey: "sk-test")
        #expect(request.url?.absoluteString == "https://api.openai.com/v1/responses")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "authorization") == "Bearer sk-test")
        let data = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(body.keys) == ["model", "instructions", "input", "stream", "store", "reasoning"])
        #expect(body["store"] as? Bool == false)
        #expect(body["stream"] as? Bool == true)
        #expect(body["input"] as? [[String: String]] == [["role": "user", "content": "Hello"]])
        #expect(body["instructions"] as? String == AIQuery.instructions)
        #expect(body["reasoning"] as? [String: String] == ["effort": "max"])
        let withoutEffort = AIQuery(message: "Hello", attachments: [], choice: ModelChoice(provider: .openAI, model: "gpt-6.2-sol"))
        let plain = try #require(self.api.answerRequest(for: withoutEffort, after: [], apiKey: "").httpBody)
        #expect((try JSONSerialization.jsonObject(with: plain) as? [String: Any])?["reasoning"] == nil)
    }

    @Test(arguments: [
        ("{\"type\": \"response.refusal.delta\", \"delta\": \"No\"}", AIError.refused),
        ("{\"type\": \"response.incomplete\", \"response\": {\"incomplete_details\": {\"reason\": \"max_output_tokens\"}}}", .answerCutOff),
        ("{\"type\": \"response.incomplete\", \"response\": {\"incomplete_details\": {\"reason\": \"content_filter\"}}}", .refused),
        ("{\"type\": \"response.failed\", \"response\": {\"error\": {\"code\": \"server_error\"}}}", .temporarilyUnavailable),
        ("{\"type\": \"response.failed\", \"response\": {\"error\": {\"code\": \"context_length_exceeded\"}}}", .tooLong),
        ("{\"type\": \"error\", \"code\": \"rate_limit_exceeded\"}", .rateLimited(retryAfter: nil)), ("{\"type\": \"error\", \"code\": \"credit_balance_exhausted\"}", .usageLimitReached),
        ("{}", .unusableResponse)
    ])
    func anAnswerThatFailsSaysWhy(event: String, error: AIError) {
        #expect(throws: error) { try self.api.event(from: Data(event.utf8)) }
    }

    @Test func aModelThatIsGoneIsReported() {
        let body = Data("{\"error\": {\"type\": \"invalid_request_error\", \"code\": \"model_not_found\"}}".utf8)
        #expect(self.api.error(status: 400, body: body, retryAfter: nil) == .modelUnavailable)
        #expect(self.api.error(status: 429, body: Data("{\"error\": {\"code\": \"rate_limit_exceeded\"}}".utf8), retryAfter: "5") == .rateLimited(retryAfter: 5))
    }
}

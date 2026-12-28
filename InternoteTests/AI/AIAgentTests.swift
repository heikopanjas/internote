import Foundation
import Testing

@testable import Internote

/// Whole conversations, with the requests and streams of both providers.
@MainActor
struct AIAgentTests {
    static let first = "https://example.com/a?b=1&c=ü"
    static let second = "id:3b6f0c2e-9a41"

    let clients = ProviderClientTests()

    final class Log {
        var progress: [AIProgress] = []
        var calls: [LinkCall] = []

        /// The answer as the popup shows it.
        var text: String {
            return self.progress.reduce("") { text, progress in
                if case .text(let piece) = progress {
                    return text + piece
                }
                return ""
            }
        }
    }

    let log = Log()

    func query(_ provider: ProviderID) -> AIQuery {
        return AIQuery(message: "Was steht da?", attachments: [], choice: ModelChoice(provider: provider, model: "model"), canReadLinks: true)
    }

    func ask(_ http: HTTPClientStub, _ provider: ProviderID = .claude, onCall: @escaping () -> Void = {}) async throws(AIError) {
        let log = self.log
        let agent = AIAgent(client: self.clients.client(http, provider)) { call in
            log.calls.append(call)
            onCall()
            return call.link == Self.second ? LinkResult(text: "Refused", isError: true) : LinkResult(text: "The page")
        }
        try await agent.answer(to: self.query(provider)) { log.progress.append($0) }
    }

    func body(_ request: URLRequest) throws -> JSONValue {
        return try JSONDecoder().decode(JSONValue.self, from: try #require(request.httpBody))
    }

    @Test func claudeReadsLinksAndThenAnswers() async throws {
        let http = HTTPClientStub(
            .response(AnswerStreams.claudeLinks(Self.first, Self.second)), .response(AnswerStreams.claudeStart + AnswerStreams.claudeEnd("end_turn")))
        try await self.ask(http)
        #expect(self.log.calls.map(\.link) == [Self.first, Self.second])
        #expect(self.log.text == AnswerStreams.text)
        #expect(self.log.progress.contains(.text("Ich lese ")) == true)
        #expect(http.requests.count == 2)
        let start = try self.body(http.requests[0])
        let next = try self.body(http.requests[1])
        for name in ["tools", "system", "model", "max_tokens", "cache_control"] {
            #expect(start[name] != nil)
            #expect(start[name] == next[name])
        }
        #expect(start["cache_control"] == ["type": "ephemeral"])
        #expect(start["system"]?.text?.contains("read_link") == true)
        #expect(start["tools"] == [["name": "read_link", "description": .string(LinkTool.description), "input_schema": LinkTool.schema]])
        let message: JSONValue = ["role": "user", "content": "Was steht da?"]
        #expect(start["messages"] == [message])
        // The model's part goes back as it came, with its reasoning.
        #expect(
            next["messages"] == [
                message,
                [
                    "role": "assistant",
                    "content": [
                        ["type": "thinking", "thinking": "", "signature": "EqQB/+=="], ["type": "redacted_thinking", "data": "abc"], ["type": "text", "text": "Ich lese das."],
                        ["type": "tool_use", "id": "toolu_1", "name": "read_link", "input": ["link": .string(Self.first)]],
                        ["type": "tool_use", "id": "toolu_2", "name": "read_link", "input": ["link": .string(Self.second)]]
                    ]
                ],
                [
                    "role": "user",
                    "content": [
                        ["type": "tool_result", "tool_use_id": "toolu_1", "content": "The page", "is_error": false],
                        ["type": "tool_result", "tool_use_id": "toolu_2", "content": "Refused", "is_error": true]
                    ]
                ]
            ])
    }

    @Test func openAIReadsLinksAndThenAnswers() async throws {
        let http = HTTPClientStub(.response(AnswerStreams.openAILinks(Self.first)), .response(AnswerStreams.openAIStart + AnswerStreams.openAIEnd))
        try await self.ask(http, .openAI)
        #expect(self.log.calls.map(\.link) == [Self.first])
        #expect(self.log.text == AnswerStreams.text)
        let start = try self.body(http.requests[0])
        let next = try self.body(http.requests[1])
        #expect(start["tools"] == next["tools"])
        #expect(
            start["tools"] == [["type": "function", "name": "read_link", "description": .string(LinkTool.description), "parameters": LinkTool.schema, "strict": true]])
        #expect(next["store"] == false)
        #expect(
            next["input"] == [
                ["role": "user", "content": "Was steht da?"], ["id": "rs_1", "type": "reasoning", "summary": [], "encrypted_content": "gAAA=="],
                ["id": "msg_1", "type": "message", "role": "assistant", "phase": "commentary"],
                ["id": "fc_1", "call_id": "call_1", "type": "function_call", "name": "read_link", "arguments": .string("{\"link\":\"\(Self.first)\"}")],
                ["type": "function_call_output", "call_id": "call_1", "output": "The page"]
            ])
    }

    @Test func aModelThatOnlyAsksIsStopped() async {
        let http = HTTPClientStub(.response(AnswerStreams.openAILinks(Self.first)))
        await #expect(throws: AIError.tooManyLinks) { try await self.ask(http, .openAI) }
        #expect(http.requests.count == AIAgent.maximumRequests)
        #expect(self.log.calls.count == AIAgent.maximumRequests - 1)
    }

    /// Once the user stopped, neither another link is read nor another request sent.
    @Test func stoppingEndsTheConversation() async {
        let http = HTTPClientStub(.response(AnswerStreams.claudeLinks(Self.first, Self.second)))
        let task = Task {
            try await self.ask(http) { withUnsafeCurrentTask { $0?.cancel() } }
        }
        await #expect(throws: AIError.stopped) { try await task.value }
        #expect(self.log.calls.count == 1)
        #expect(http.requests.count == 1)
    }

    @Test func aWrongCallHasNoLink() async throws {
        let calls =
            AnswerStreams.claudeCall(0, id: "1", name: "other", pieces: ["{\\\"link\\\": \\\"a\\\"}"]) + AnswerStreams.claudeCall(1, id: "2", pieces: [])
            + AnswerStreams.claudeCall(2, id: "3", pieces: ["{\\\"link\\\": 1}"]) + AnswerStreams.claudeEnd("tool_use")
        try await self.ask(HTTPClientStub(.response(calls), .response(AnswerStreams.claudeEnd("end_turn"))))
        #expect(self.log.calls.map(\.id) == ["1", "2", "3"])
        #expect(self.log.calls.map(\.link) == [nil, nil, nil])
    }

    @Test(arguments: [
        AnswerStreams.claudeCall(0, id: "1", pieces: ["{\\\"link\\\": "]) + AnswerStreams.claudeEnd("tool_use"), AnswerStreams.claudeEnd("tool_use")
    ])
    func aBrokenCallIsUnusable(stream: String) async {
        await #expect(throws: AIError.unusableResponse) { try await self.ask(HTTPClientStub(.response(stream))) }
        #expect(self.log.calls.isEmpty == true)
    }

    @Test func aBrokenCallOfOpenAIIsUnusable() async {
        for call in [AnswerStreams.openAICall("{"), AnswerStreams.openAICall("{}", id: "")] {
            await #expect(throws: AIError.unusableResponse) { try await self.ask(HTTPClientStub(.response(call + AnswerStreams.openAIEnd)), .openAI) }
        }
        #expect(self.log.calls.isEmpty == true)
    }

    /// A connection that breaks in the middle of a call reads nothing.
    @Test func aCallThatIsCutOffIsNotFollowed() async {
        let start = AnswerStreams.claudeCall(0, id: "1", pieces: ["{\\\"link\\\": \\\"https://example.com/"])
        await #expect(throws: AIError.interrupted) { try await self.ask(HTTPClientStub(.interrupted(start))) }
        #expect(self.log.calls.isEmpty == true)
    }

    @Test func theModelIsToldWhereItMayOpenAnyPage() {
        var query = self.query(.claude)
        #expect(query.instructions.contains("any page") == false)
        query.websites = ["github.com", "gnu.org"].compactMap(WebDomain.init)
        #expect(query.instructions.hasSuffix("The websites, with their subdomains: github.com, gnu.org") == true)
        query.canReadLinks = false
        #expect(query.instructions == AIQuery.instructions)
    }

    @Test func withoutLinksThereIsNoTool() async throws {
        #expect(AIQuery(message: "", attachments: [], choice: .standard).instructions == AIQuery.instructions)
        for provider in [ProviderID.claude, .openAI] {
            let query = AIQuery(message: "?", attachments: [], choice: ModelChoice(provider: provider, model: "model"))
            let body = try self.body(provider.api.answerRequest(for: query, after: [], apiKey: ""))
            #expect(body["tools"] == nil)
            #expect(body["cache_control"] == nil)
        }
    }
}

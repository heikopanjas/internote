import Foundation

/// Reads an answer's stream from OpenAI's API and keeps the items the model finished.
///
/// Checked against https://developers.openai.com/api/docs/guides/function-calling on 2026-12-28.
internal struct OpenAIAnswerReader: AnswerReader {
    /// The parts of a stream's event that matter here. Which of them it has depends on its type.
    private struct Event: Decodable {
        struct Reason: Decodable {
            let reason: String?
        }

        struct Failure: Decodable {
            let code: String?
        }

        struct Response: Decodable {
            let error: Failure?
            let incompleteDetails: Reason?
            let usage: TokenUsage?
        }

        let type: String
        let delta: String?
        let item: JSONValue?
        let response: Response?
        /// Of an `error` event.
        let code: String?
    }

    internal let api: OpenAIAPI
    private var items: [JSONValue] = []

    internal init(api: OpenAIAPI) {
        self.api = api
    }

    internal mutating func event(from data: Data) throws(AIError) -> AnswerEvent {
        let event = try self.api.decode(Event.self, from: data)
        switch event.type {
            case "response.output_text.delta":
                return .text(event.delta ?? "")
            case "response.output_item.done":
                if let item = event.item {
                    self.items.append(item)
                }
                return .ignored
            case "response.completed":
                let calls = try self.calls()
                return calls.isEmpty == true ? .completed(event.response?.usage) : .wantsLinks(AITurn(items: self.items, calls: calls), event.response?.usage)
            case "response.refusal.delta":
                throw AIError.refused
            case "response.incomplete":
                throw event.response?.incompleteDetails?.reason == "max_output_tokens" ? AIError.answerCutOff : AIError.refused
            case "response.failed", "error":
                let code = event.code ?? event.response?.error?.code
                throw OpenAIAPI.error(named: [code]) ?? (code == "rate_limit_exceeded" ? .rateLimited(retryAfter: nil) : .temporarilyUnavailable)
            default:
                return .ignored
        }
    }

    private func calls() throws(AIError) -> [LinkCall] {
        var calls: [LinkCall] = []
        for item in self.items where item["type"] == "function_call" {
            guard let id = item["call_id"]?.text, let arguments = item["arguments"]?.text else {
                throw AIError.unusableResponse
            }
            // What it gives the tool is JSON inside a text.
            let input = try self.api.decode(JSONValue.self, from: Data(arguments.utf8))
            calls.append(LinkCall(id: id, tool: item["name"]?.text, input: input))
        }
        return calls
    }
}

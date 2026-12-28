import Foundation

/// Reads an answer's stream from Anthropic's API and puts the blocks it comes in together again.
///
/// Checked against https://platform.claude.com/docs/en/build-with-claude/streaming on 2026-12-28.
internal struct ClaudeAnswerReader: AnswerReader {
    /// The parts of a stream's event that matter here. Which of them it has depends on its type.
    private struct Event: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
            let thinking: String?
            let signature: String?
            let partialJson: String?
            let stopReason: String?
        }

        let type: String
        let index: Int?
        let contentBlock: JSONValue?
        let delta: Delta?
        let usage: TokenUsage?
    }

    internal let api: ClaudeAPI
    /// What the model wrote so far, by the blocks' numbers.
    private var blocks: [Int: JSONValue] = [:]
    /// What it gives the tool, which arrives as pieces of JSON.
    private var inputs: [Int: String] = [:]

    internal init(api: ClaudeAPI) {
        self.api = api
    }

    internal mutating func event(from data: Data) throws(AIError) -> AnswerEvent {
        let event = try self.api.decode(Event.self, from: data)
        switch event.type {
            case "content_block_start":
                if let index = event.index {
                    self.blocks[index] = event.contentBlock
                }
                return .ignored
            case "content_block_delta":
                if let index = event.index, let delta = event.delta {
                    self.add(delta, to: index)
                }
                // Reasoning comes in deltas of other kinds.
                return event.delta?.type == "text_delta" ? .text(event.delta?.text ?? "") : .ignored
            case "message_delta":
                return try event.delta?.stopReason.map { reason throws(AIError) in try self.end(for: reason, usage: event.usage) } ?? .ignored
            case "error":
                // The response started with status 200, so an error of an unknown type counts as the server's.
                throw self.api.error(status: 500, body: data, retryAfter: nil)
            default:
                return .ignored
        }
    }

    private mutating func add(_ delta: Event.Delta, to index: Int) -> Void {
        self.inputs[index, default: ""] += delta.partialJson ?? ""
        guard case .object(var block)? = self.blocks[index] else {
            return
        }
        for (name, piece) in [("text", delta.text), ("thinking", delta.thinking), ("signature", delta.signature)] {
            if let piece = piece {
                block[name] = .string((block[name]?.text ?? "") + piece)
            }
        }
        self.blocks[index] = .object(block)
    }

    private func end(for stopReason: String, usage: TokenUsage?) throws(AIError) -> AnswerEvent {
        switch stopReason {
            case "end_turn", "stop_sequence":
                return .completed(usage)
            case "tool_use":
                return .wantsLinks(try self.turn(), usage)
            case "refusal":
                throw AIError.refused
            case "max_tokens", "model_context_window_exceeded":
                throw AIError.answerCutOff
            default:
                throw AIError.unusableResponse
        }
    }

    /// The blocks as they are after their last piece. Only the stop reason says that a call is whole: its block may never be closed.
    private func turn() throws(AIError) -> AITurn {
        var items: [JSONValue] = []
        var calls: [LinkCall] = []
        for (index, block) in self.blocks.sorted(by: { $0.key < $1.key }) {
            guard case .object(var values) = block, values["type"] == "tool_use", let id = values["id"]?.text else {
                items.append(block)
                continue
            }
            if let input = self.inputs[index], input.isEmpty == false {
                values["input"] = try self.api.decode(JSONValue.self, from: Data(input.utf8))
            }
            items.append(.object(values))
            calls.append(LinkCall(id: id, tool: values["name"]?.text, input: values["input"]))
        }
        guard calls.isEmpty == false else {
            throw AIError.unusableResponse
        }
        return AITurn(items: items, calls: calls)
    }
}

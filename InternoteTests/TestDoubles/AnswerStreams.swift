import Foundation

/// Answers as both providers stream them, in the documented shape. None is from a real response.
enum AnswerStreams {
    static let pieces = ["* Mi", "lch\\n", "- kau", "fen 🥛"]
    static let text = "* Milch\n- kaufen 🥛"

    private static func event(_ json: String) -> String {
        let type = json.split(separator: "\"")[3]
        return "event: \(type)\ndata: \(json)\n\n"
    }

    static let claudeStart =
        Self.event("{\"type\": \"message_start\", \"message\": {\"id\": \"msg_1\", \"content\": [], \"stop_reason\": null, \"usage\": {\"input_tokens\": 25, \"output_tokens\": 1}}}")
        + Self.event("{\"type\": \"content_block_start\", \"index\": 0, \"content_block\": {\"type\": \"thinking\", \"thinking\": \"\"}}") + Self.event("{\"type\": \"ping\"}")
        + Self.event("{\"type\": \"content_block_delta\", \"index\": 0, \"delta\": {\"type\": \"thinking_delta\", \"thinking\": \"Hmm\"}}")
        + Self.event("{\"type\": \"content_block_stop\", \"index\": 0}")
        + Self.pieces.map { Self.event("{\"type\": \"content_block_delta\", \"index\": 1, \"delta\": {\"type\": \"text_delta\", \"text\": \"\($0)\"}}") }.joined()

    static func claudeEnd(_ reason: String) -> String {
        return Self.event("{\"type\": \"message_delta\", \"delta\": {\"stop_reason\": \"\(reason)\", \"stop_sequence\": null}, \"usage\": {\"output_tokens\": 15}}")
            + Self.event("{\"type\": \"message_stop\"}")
    }

    static let openAIStart =
        Self.event("{\"type\": \"response.created\", \"response\": {\"id\": \"resp_1\", \"error\": null, \"incomplete_details\": null, \"usage\": null}}")
        + Self.event("{\"type\": \"response.output_item.added\", \"output_index\": 0, \"item\": {\"type\": \"reasoning\", \"summary\": []}}")
        + Self.pieces.map { Self.event("{\"type\": \"response.output_text.delta\", \"item_id\": \"msg_1\", \"delta\": \"\($0)\"}") }.joined()

    static let openAIEnd = Self.event("{\"type\": \"response.completed\", \"response\": {\"status\": \"completed\", \"usage\": {\"input_tokens\": 30, \"output_tokens\": 90}}}")
}

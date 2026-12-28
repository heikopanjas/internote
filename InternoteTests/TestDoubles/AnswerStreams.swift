import Foundation

@testable import Internote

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

    /// Reasoning, a remark, and two links wanted at once, the second one with its input in pieces. The last block is never closed.
    static func claudeLinks(_ first: String, _ second: String) -> String {
        let split = second.index(second.startIndex, offsetBy: 5)
        return Self.event("{\"type\": \"content_block_start\", \"index\": 0, \"content_block\": {\"type\": \"thinking\", \"thinking\": \"\"}}")
            + Self.event("{\"type\": \"content_block_delta\", \"index\": 0, \"delta\": {\"type\": \"thinking_delta\", \"thinking\": \"\"}}")
            + Self.event("{\"type\": \"content_block_delta\", \"index\": 0, \"delta\": {\"type\": \"signature_delta\", \"signature\": \"EqQB/+==\"}}")
            + Self.event("{\"type\": \"content_block_stop\", \"index\": 0}")
            + Self.event("{\"type\": \"content_block_start\", \"index\": 1, \"content_block\": {\"type\": \"redacted_thinking\", \"data\": \"abc\"}}")
            + Self.event("{\"type\": \"content_block_start\", \"index\": 2, \"content_block\": {\"type\": \"text\", \"text\": \"\"}}")
            + Self.event("{\"type\": \"content_block_delta\", \"index\": 2, \"delta\": {\"type\": \"text_delta\", \"text\": \"Ich lese \"}}")
            + Self.event("{\"type\": \"content_block_delta\", \"index\": 2, \"delta\": {\"type\": \"text_delta\", \"text\": \"das.\"}}")
            + Self.claudeCall(3, id: "toolu_1", pieces: ["{\\\"link\\\": \\\"\(first)\\\"}"])
            + Self.claudeCall(4, id: "toolu_2", pieces: ["", "{\\\"link\\\":", " \\\"\(second[..<split])", "\(second[split...])\\\"}"])
            + Self.claudeEnd("tool_use")
    }

    static func claudeCall(_ index: Int, id: String, name: String = LinkTool.name, pieces: [String]) -> String {
        return Self.event(
            "{\"type\": \"content_block_start\", \"index\": \(index), \"content_block\": {\"type\": \"tool_use\", \"id\": \"\(id)\", \"name\": \"\(name)\", \"input\": {}}}")
            + pieces.map {
                Self.event("{\"type\": \"content_block_delta\", \"index\": \(index), \"delta\": {\"type\": \"input_json_delta\", \"partial_json\": \"\($0)\"}}")
            }.joined()
    }

    static func openAILinks(_ link: String) -> String {
        return Self.openAIItem("{\"id\": \"rs_1\", \"type\": \"reasoning\", \"summary\": [], \"encrypted_content\": \"gAAA==\"}")
            + Self.event("{\"type\": \"response.output_text.delta\", \"item_id\": \"msg_1\", \"delta\": \"Ich lese das.\"}")
            + Self.openAIItem("{\"id\": \"msg_1\", \"type\": \"message\", \"role\": \"assistant\", \"phase\": \"commentary\"}")
            + Self.event("{\"type\": \"response.function_call_arguments.delta\", \"item_id\": \"fc_1\", \"delta\": \"{\"}")
            + Self.openAICall("{\\\"link\\\":\\\"\(link)\\\"}") + Self.openAIEnd
    }

    static func openAICall(_ arguments: String, id: String = "\"call_id\": \"call_1\", ") -> String {
        return Self.openAIItem("{\"id\": \"fc_1\", \(id)\"type\": \"function_call\", \"name\": \"read_link\", \"arguments\": \"\(arguments)\"}")
    }

    private static func openAIItem(_ item: String) -> String {
        return Self.event("{\"type\": \"response.output_item.done\", \"item\": \(item)}")
    }
}

import Foundation

/// Reads the events of one answer's stream in their order. It remembers what the model wrote, since links it wants to read arrive in pieces.
internal protocol AnswerReader: Sendable {
    mutating func event(from data: Data) throws(AIError) -> AnswerEvent
}

import Foundation

@testable import Internote

extension ModelAPI {
    /// Reads an event on its own, as the first of a stream.
    func event(from data: Data) throws(AIError) -> AnswerEvent {
        var reader = self.reader()
        return try reader.event(from: data)
    }
}

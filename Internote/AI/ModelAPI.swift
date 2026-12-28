import Foundation

/// What sets one provider's API apart: its requests, its answers, and its errors.
internal protocol ModelAPI: Sendable {
    var provider: ProviderID { get }
    /// The model to start with.
    var defaultModel: String { get }

    /// A problem with a key that makes sending it pointless.
    func problem(withKey key: String) -> AIError?
    func modelsRequest(apiKey: String) -> URLRequest
    /// The models of an answer that can take part in a conversation, the best to choose from first.
    func models(from data: Data) throws(AIError) -> [ModelInfo]
    /// A request whose answer comes as a stream. After steps the model goes on where it wanted to read links.
    func answerRequest(for query: AIQuery, after steps: [AIStep], apiKey: String) -> URLRequest
    /// Reads one such stream.
    func reader() -> any AnswerReader
    func error(status: Int, body: Data, retryAfter: String?) -> AIError
}

extension ModelAPI {
    /// Listing models takes a moment; a connection that hangs shouldn't take longer.
    internal static var listTimeout: TimeInterval {
        return 30
    }

    /// How long an answer's stream may be silent. A model can think for minutes before it writes.
    internal static var answerTimeout: TimeInterval {
        return 600
    }

    internal func decode<Answer: Decodable>(_ type: Answer.Type, from data: Data) throws(AIError) -> Answer {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: data)
        }
        catch {
            throw AIError.unusableResponse
        }
    }
}

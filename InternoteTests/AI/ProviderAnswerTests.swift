import Foundation
import Security
import Testing

@testable import Internote

/// Asking a question and reading its answer, on the main actor as the interface does.
@MainActor
struct ProviderAnswerTests {
    let clients = ProviderClientTests()

    /// Collects what arrives.
    final class Answer {
        var pieces: [String] = []
    }

    func ask(_ reply: HTTPClientStub.Reply, _ provider: ProviderID = .claude) async -> (text: String, error: AIError?) {
        let answer = Answer()
        let query = AIQuery(message: "?", attachments: [], choice: ModelChoice(provider: provider, model: "model"))
        do {
            let turn = try await self.clients.client(HTTPClientStub(reply), provider).answer(to: query, after: []) { answer.pieces.append($0) }
            #expect(turn == nil)
        }
        catch {
            return (answer.pieces.joined(), error)
        }
        return (answer.pieces.joined(), nil)
    }

    @Test func answersArrivePieceByPiece() async {
        let claude = await self.ask(.response(AnswerStreams.claudeStart + AnswerStreams.claudeEnd("end_turn")))
        #expect(claude.text == AnswerStreams.text)
        #expect(claude.error == nil)
        let openAI = await self.ask(.response(AnswerStreams.openAIStart + AnswerStreams.openAIEnd), .openAI)
        #expect(openAI.text == AnswerStreams.text)
        #expect(openAI.error == nil)
    }

    /// Nothing but the text and its end is needed.
    @Test func anAnswerWithoutCountsIsComplete() async {
        let claude = "data: {\"type\": \"content_block_delta\", \"delta\": {\"type\": \"text_delta\"}}\ndata: {\"type\": \"message_delta\", \"delta\": {\"stop_reason\": \"end_turn\"}}\n"
        let answer = await self.ask(.response(claude))
        #expect(answer.text == "")
        #expect(answer.error == nil)
        let openAI = "data: {\"type\": \"response.output_text.delta\"}\ndata: {\"type\": \"response.completed\"}\n"
        #expect(await self.ask(.response(openAI), .openAI).error == nil)
    }

    /// Whatever ends an answer early, what arrived stays.
    @Test func anAnswerThatEndsEarlyIsNotComplete() async {
        for reply in [HTTPClientStub.Reply.response(AnswerStreams.claudeStart), .interrupted(AnswerStreams.claudeStart)] {
            let answer = await self.ask(reply)
            #expect(answer.text == AnswerStreams.text)
            #expect(answer.error == .interrupted)
        }
        let long = await self.ask(.response(AnswerStreams.claudeStart + AnswerStreams.claudeEnd("max_tokens")))
        #expect(long.text == AnswerStreams.text)
        #expect(long.error == .answerCutOff)
        #expect(await self.ask(.response(AnswerStreams.openAIStart), .openAI).error == .interrupted)
    }

    @Test func aQuestionThatIsNotAnsweredSaysWhy() async {
        #expect(await self.ask(.failure).error == .networkUnavailable)
        #expect(await self.ask(.notHTTP).error == .unusableResponse)
        #expect(await self.ask(.response("{\"type\": \"error\",\n\"error\": {\"type\": \"billing_error\"}}", status: 402)).error == .usageLimitReached)
        #expect(await self.ask(.response("", status: 404)).error == .modelUnavailable)
        self.clients.keychain.copyStatus = errSecItemNotFound
        #expect(await self.ask(.response("")).error == .missingAPIKey)
    }

    @Test(arguments: [AnswerStreams.claudeStart, ""])
    func anAnswerCanBeStopped(start: String) async {
        let answer = Answer()
        let client = self.clients.client(HTTPClientStub(.silent(start)))
        let task = Task {
            try await client.answer(to: ClaudeAPITests.query(), after: []) { answer.pieces.append($0) }
        }
        let expected = start.isEmpty == true ? "" : AnswerStreams.text
        await waitUntil { answer.pieces.joined() == expected }
        task.cancel()
        await #expect(throws: AIError.stopped) { try await task.value }
        #expect(answer.pieces.joined() == expected)
    }
}

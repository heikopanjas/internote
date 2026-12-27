import Foundation
import Testing

@testable import Internote

struct LineSequenceTests {
    static func lines(of text: String) async throws -> [String] {
        var lines: [String] = []
        for try await line in LineSequence(bytes: ByteSequence(data: Data(text.utf8))) {
            lines.append(String(decoding: line, as: UTF8.self))
        }
        return lines
    }

    @Test func onlyLineFeedsEndALine() async throws {
        #expect(try await Self.lines(of: "a\n\nb\r\nc") == ["a", "", "b", "c"])
        #expect(try await Self.lines(of: "a\n") == ["a"])
        #expect(try await Self.lines(of: "") == [])
        #expect(try await Self.lines(of: "a\u{2028}b\u{2029}c\u{85}d\n") == ["a\u{2028}b\u{2029}c\u{85}d"])
    }

    @Test func aBrokenConnectionThrows() async {
        await #expect(throws: URLError.self) {
            for try await _ in LineSequence(bytes: ByteSequence(data: Data("a".utf8), error: URLError(.networkConnectionLost))) {}
        }
    }

    @Test func sessionsStreamTheLinesOfAResponse() async throws {
        let url = try #require(URL(string: "https://example.com/stream"))
        let (stream, response) = try await URLProtocolStub.session().lines(for: URLRequest(url: url))
        var lines: [String] = []
        for try await line in stream {
            lines.append(String(decoding: line, as: UTF8.self))
        }
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(lines == ["event: a", "data: {\"text\":\"x\u{2028}y\"}", "", "data: end"])
    }
}

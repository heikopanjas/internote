import Foundation
import Testing

@testable import Internote

struct JSONValueTests {
    private struct Body: Codable, Equatable {
        let rawValue: JSONValue
    }

    static let source = "{\"raw_value\":{\"a_b\":[1,2.5,true,false,null,\"x_y ü/\"],\"cD\":{\"e_f\":{}},\"n\":-3}}"
    static let value: JSONValue = [
        "a_b": [.integer(1), .number(2.5), true, false, .null, "x_y ü/"], "cD": ["e_f": [:]], "n": .integer(-3)
    ]

    /// What a provider sent has to go back unchanged, though the coders convert names.
    @Test func namesStayAsTheyAre() throws {
        let body = try ClaudeAPI().decode(Body.self, from: Data(Self.source.utf8))
        #expect(body.rawValue == Self.value)
        var request = URLRequest(url: URL(filePath: "/"))
        request.setBody(body)
        #expect(request.httpBody.map { String(decoding: $0, as: UTF8.self) } == Self.source)
    }

    @Test func partsAreFoundByName() {
        #expect(Self.value["cD"]?["e_f"] == [:])
        #expect(Self.value["missing"] == nil)
        #expect(JSONValue.string("text")["name"] == nil)
        #expect(JSONValue.string("text").text == "text")
        #expect(JSONValue.null.text == nil)
    }
}

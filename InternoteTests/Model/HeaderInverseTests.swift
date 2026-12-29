import IntertextText
import Testing

@testable import Internote

struct HeaderInverseTests {
    static func changed(_ source: String, _ edits: [TextReplacement]) throws -> String {
        return try TextSnapshot(source).replacing(edits).string
    }

    @Test(
        arguments: [
            "#+INTERNOTE_SHARING: private\n#+TITLE: ä\n#+internote_sharing:  Public \r\n\nText", "#+INTERNOTE_SHARING: public\n#+INTERNOTE_SHARING: private\nText",
            "#+INTERNOTE_SHARING:\r#+INTERNOTE_SHARING: privat\rText", "#+TITLE: T\n\nText", ""
        ], [NoteSharing.protected, nil])
    func everyByteComesBack(source: String, sharing: NoteSharing?) throws {
        let edits = NoteSharing.setting(sharing, in: source)
        let inverse = HeaderInverse(of: edits, in: source)
        let changed = try Self.changed(source, edits)
        // The text below doesn't matter.
        let edited = changed + "Mehr"
        let back = try Self.changed(edited, try #require(inverse.edits(in: edited)))
        #expect(back.utf8.elementsEqual((source + "Mehr").utf8) == true)
        #expect(NoteSharing(source: back) == NoteSharing(source: source))
    }

    @Test func anotherHeaderIsLeftAlone() {
        let source = "#+TITLE: T\n#+INTERNOTE_SHARING: private\n"
        let inverse = HeaderInverse(of: NoteSharing.setting(.public, in: source), in: source)
        #expect(inverse.edits(in: "#+TITLE: T\n#+INTERNOTE_SHARING: public\n") != nil)
        #expect(inverse.edits(in: "#+TITLE: U\n#+INTERNOTE_SHARING: public\n") == nil)
        #expect(inverse.edits(in: "") == nil)
    }
}

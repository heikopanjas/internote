import Testing

@testable import Internote

struct NoteAccessTests {
    static func source(_ lines: String...) -> String {
        return ":PROPERTIES:\n:ID: x\n" + lines.map { $0 + "\n" }.joined() + ":END:\n\nText\n"
    }

    @Test(
        arguments: [
            (Self.source(), nil), (Self.source(":ACCESS: public"), .public), (Self.source(":access: Protected"), .protected), (Self.source(":ACCESS: private"), .private),
            // A typo or a missing value protects the note, and so does the strictest of several.
            (Self.source(":ACCESS: pubic"), .private), (Self.source(":ACCESS:"), .private), (Self.source(":ACCESS: protected", ":ACCESS: public"), .protected)
        ] as [(String, NoteAccess?)])
    func accessIsReadFromTheSource(source: String, expected: NoteAccess?) {
        #expect(NoteAccess(source: source) == expected)
    }

    @Test func everyAccessHasAName() {
        #expect(NoteAccess.allCases.map(\.displayName) == ["Public", "Protected", "Private"])
        #expect(NoteAccess.allCases.sorted() == [.public, .protected, .private])
    }
}

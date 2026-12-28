import Testing

@testable import Internote

struct NoteSharingTests {
    static func source(_ lines: String...) -> String {
        return ":PROPERTIES:\n:ID: x\n:END:\n" + lines.map { $0 + "\n" }.joined() + "\nText\n"
    }

    @Test(
        arguments: [
            (Self.source(), nil), (Self.source("#+INTERNOTE_SHARING: public"), .public), (Self.source("#+internote_sharing: Protected"), .protected),
            (Self.source("#+INTERNOTE_SHARING: private"), .private),
            // The property of 0.31 doesn't count anymore.
            (":PROPERTIES:\n:ACCESS: private\n:END:\n", nil),
            // A typo or a missing value protects the note, and so does the strictest of several.
            (Self.source("#+INTERNOTE_SHARING: pubic"), .private), (Self.source("#+INTERNOTE_SHARING:"), .private),
            (Self.source("#+INTERNOTE_SHARING: protected", "#+INTERNOTE_SHARING: public"), .protected)
        ] as [(String, NoteSharing?)])
    func sharingIsReadFromTheSource(source: String, expected: NoteSharing?) {
        #expect(NoteSharing(source: source) == expected)
    }

    @Test func everySharingHasAName() {
        #expect(NoteSharing.allCases.map(\.displayName) == ["Public", "Protected", "Private"])
        #expect(NoteSharing.allCases.sorted() == [.public, .protected, .private])
    }
}

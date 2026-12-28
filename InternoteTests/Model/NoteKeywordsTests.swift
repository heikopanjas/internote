import IntertextText
import Testing

@testable import Internote

struct NoteKeywordsTests {
    static let drawer = ":PROPERTIES:\n:ID:       x\n:END:\n"
    static let name = "INTERNOTE_X"

    static func setting(_ value: String?, in source: String) throws -> String {
        return try TextSnapshot(source).replacing(NoteKeywords.setting(Self.name, to: value, in: source)).string
    }

    @Test(arguments: [
        // A new line goes below the last keyword, else below the drawer, else to the start.
        ("\(Self.drawer)#+TITLE: T\n#+FILETAGS: :a:\n\nText\n", "\(Self.drawer)#+TITLE: T\n#+FILETAGS: :a:\n#+INTERNOTE_X: neu\n\nText\n"),
        ("\(Self.drawer)Text\n", "\(Self.drawer)#+INTERNOTE_X: neu\nText\n"), ("Text\n", "#+INTERNOTE_X: neu\nText\n"), ("", "#+INTERNOTE_X: neu\n"),
        ("#+TITLE: T", "#+TITLE: T\n#+INTERNOTE_X: neu\n"),
        // Never before a drawer, which org wouldn't find anymore, nor between a caption and its picture.
        ("\n\(Self.drawer)Text\n", "\n\(Self.drawer)#+INTERNOTE_X: neu\nText\n"), ("# c\n\(Self.drawer)", "# c\n\(Self.drawer)#+INTERNOTE_X: neu\n"),
        ("#+TITLE: T\n#+CAPTION: c\n[[file:a.png]]\n", "#+TITLE: T\n#+INTERNOTE_X: neu\n#+CAPTION: c\n[[file:a.png]]\n"),
        // An existing line keeps its name and its spaces, also at the end.
        ("#+internote_x:   alt \nText\n", "#+internote_x:   neu \nText\n"), ("#+INTERNOTE_X:\n", "#+INTERNOTE_X: neu\n"), ("#+INTERNOTE_X:alt\n", "#+INTERNOTE_X: neu\n"),
        // One line is left of several.
        ("#+INTERNOTE_X: a\n#+TITLE: T\n#+INTERNOTE_X: b\n", "#+TITLE: T\n#+INTERNOTE_X: neu\n"),
        // The note's own line endings stay.
        ("#+TITLE: ä\r\nText\r\n", "#+TITLE: ä\r\n#+INTERNOTE_X: neu\r\nText\r\n"), ("#+INTERNOTE_X:\r\nText\r\n", "#+INTERNOTE_X: neu\r\nText\r\n"),
        // The note has it already.
        ("#+INTERNOTE_X: neu\n", "#+INTERNOTE_X: neu\n")
    ])
    func settingChangesTheHeader(source: String, expected: String) throws {
        #expect(try Self.setting("neu", in: source) == expected)
    }

    @Test(arguments: [
        ("\(Self.drawer)#+INTERNOTE_X: a\nText\n", "\(Self.drawer)Text\n"), ("#+INTERNOTE_X: a\n#+TITLE: ö\n#+internote_x: b\n", "#+TITLE: ö\n"), ("Text\n", "Text\n")
    ])
    func nilTakesTheKeywordOut(source: String, expected: String) throws {
        #expect(try Self.setting(nil, in: source) == expected)
    }

    @Test(arguments: ["\(Self.drawer)#+TITLE: T\n\nText\n", ":PROPERTIES:\r\n:ID: x\r\n:END:\r\nText", "Text", ""])
    func settingAndTakingOutRestoresEveryByte(source: String) throws {
        #expect(try Self.setting(nil, in: Self.setting("neu", in: source)) == source)
    }

    @Test(arguments: [
        ("\(Self.drawer)#+INTERNOTE_X: a b \n", ["a b"]), ("  #+Internote_X:  ä\nText\n", ["ä"]), ("\n# c\n#\n\(Self.drawer)\n#+INTERNOTE_X: a\n", ["a"]),
        // It counts below a drawer that isn't finished, and without a space.
        (":PROPERTIES:\n:ID: x\n#+INTERNOTE_X:a\n", ["a"]), ("#+INTERNOTE_X: a", ["a"]),
        // What the text says doesn't, nor does the drawer.
        ("Text\n#+INTERNOTE_X: a\n", []), ("* H\n#+INTERNOTE_X: a\n", []), ("#+begin_example\n#+INTERNOTE_X: a\n#+end_example\n", []),
        (":PROPERTIES:\n:INTERNOTE_X: a\n:END:\n", []), ("#+INTERNOTE_XY: a\n", []), (":a\n#+INTERNOTE_X: a\n", []), ("", [])
    ])
    func valuesAreReadFromTheHeader(source: String, expected: [String]) {
        #expect(NoteKeywords.values(of: "internote_x", in: source) == expected)
    }

    @Test(arguments: [
        ("#+TITLE: ä\n#+INTERNOTE_SHARING: public\n\n#+internote_x: a\nText\n", "#+TITLE: ä\n\nText\n"), ("Text\n#+INTERNOTE_X: a\n", "Text\n#+INTERNOTE_X: a\n"),
        ("#+INTERNOTE_X: a", ""), ("#+OPTIONS: internote_x\n", "#+OPTIONS: internote_x\n")
    ])
    func aTextLosesOnlyWhatWouldCount(text: String, expected: String) {
        #expect(NoteKeywords.removingOwn(from: text) == expected)
    }
}

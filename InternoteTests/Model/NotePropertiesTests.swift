import IntertextText
import Testing

@testable import Internote

struct NotePropertiesTests {
    static let id = ":PROPERTIES:\n:ID:       x\n"

    static func setting(_ value: String?, in source: String) throws -> String {
        return try TextSnapshot(source).replacing(NoteProperties.setting("ACCESS", to: value, in: source)).string
    }

    @Test(arguments: [
        ("\(Self.id):END:\nText\n", "\(Self.id):ACCESS:   private\n:END:\nText\n"), ("Text\n", ":PROPERTIES:\n:ACCESS:   private\n:END:\nText\n"),
        ("", ":PROPERTIES:\n:ACCESS:   private\n:END:\n"),
        // An existing line keeps its name and its spaces, also at the end.
        ("\(Self.id):access:   public \n:END:\n", "\(Self.id):access:   private \n:END:\n"), ("\(Self.id):ACCESS:\n:END:\n", "\(Self.id):ACCESS: private\n:END:\n"),
        ("\(Self.id):ACCESS:public\n:END:\n", "\(Self.id):ACCESS: private\n:END:\n"),
        // One line is left of several.
        ("\(Self.id):ACCESS: public\n:ACCESS: protected\n:END:\n", "\(Self.id):ACCESS: private\n:END:\n"),
        // The note's own line endings stay.
        (":PROPERTIES:\r\n:ID: x\r\n:END:\r\nä\r\n", ":PROPERTIES:\r\n:ID: x\r\n:ACCESS:   private\r\n:END:\r\nä\r\n"),
        (":PROPERTIES:\r\n:ACCESS:\r\n:END:\r\n", ":PROPERTIES:\r\n:ACCESS: private\r\n:END:\r\n"),
        // The note has it already.
        ("\(Self.id):ACCESS: private\n:END:\n", "\(Self.id):ACCESS: private\n:END:\n")
    ])
    func settingChangesTheDrawer(source: String, expected: String) throws {
        #expect(try Self.setting("private", in: source) == expected)
    }

    @Test(arguments: [
        ("\(Self.id):ACCESS: a\n:END:\nText\n", "\(Self.id):END:\nText\n"), ("\(Self.id):ACCESS: a\n:X: ö\n:access: b\n:END:\n", "\(Self.id):X: ö\n:END:\n"),
        ("Text\n", "Text\n")
    ])
    func nilTakesThePropertyOut(source: String, expected: String) throws {
        #expect(try Self.setting(nil, in: source) == expected)
    }

    @Test(arguments: ["\(Self.id):END:\nText\n", ":PROPERTIES:\r\n:ID: x\r\n:END:\r\nText", "\(Self.id):END:"])
    func settingAndTakingOutRestoresEveryByte(source: String) throws {
        #expect(try Self.setting(nil, in: Self.setting("public", in: source)) == source)
    }

    @Test(arguments: [
        ("\(Self.id):ACCESS: a b \n:END:\n", ["a b"]), (":properties:\n  :Access:  ä\n:end:\n", ["ä"]), ("\n# c\n#\n:PROPERTIES:\n:ACCESS: a\n:END:\n", ["a"]),
        // Protected as far as it is written, and also below another drawer.
        (":PROPERTIES:\n:ACCESS: a", ["a"]), (":PROPERTIES:\n:ACCESS:a\nText\n:ACCESS: b\n", ["a"]),
        ("\(Self.id):END:\n# c\n:PROPERTIES:\n:ACCESS: a\n:END:\n", ["a"]),
        // The drawer of a heading, one in the text, and a line without a drawer aren't the note's.
        ("* H\n:PROPERTIES:\n:ACCESS: a\n:END:\n", []), ("Text\n:PROPERTIES:\n:ACCESS: a\n:END:\n", []), (":ACCESS: a\n", []), ("#+TITLE: x\n", []), ("", [])
    ])
    func valuesAreReadFromTheStartOfTheNote(source: String, expected: [String]) {
        #expect(NoteProperties.values(of: "access", in: source) == expected)
    }
}

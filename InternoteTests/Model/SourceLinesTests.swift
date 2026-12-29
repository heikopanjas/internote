import IntertextText
import Testing

@testable import Internote

/// A note's header read the same way whatever its line endings are.
struct SourceLinesTests {
    static let endings = ["\n", "\r\n", "\r"]

    @Test func everyEndingEndsALine() {
        let source = "ä\r\n\n\rb\n\r\rc"
        let lines = Array(SourceLines(source))
        #expect(lines.map(\.text) == ["ä", "", "", "b", "", "", "c"])
        #expect(lines.map(\.range) == [0 ..< 2, 4 ..< 4, 5 ..< 5, 6 ..< 7, 8 ..< 8, 9 ..< 9, 10 ..< 11])
        #expect(lines.map(\.end) == [4, 5, 6, 8, 9, 10, 11])
        #expect(lines.map { String(decoding: $0.bytes, as: UTF8.self) + String(decoding: $0.ending, as: UTF8.self) }.joined().utf8.elementsEqual(source.utf8) == true)
        #expect(Array(SourceLines("")).isEmpty == true)
        #expect(SourceLines("a\n").map(\.text) == ["a"])
    }

    /// Each line of the header with an ending of its own.
    static let mixed = [("\n", "\r"), ("\r", "\n"), ("\r\n", "\r"), ("\r", "\r\n"), ("\r", "\r"), ("\n", "\n"), ("\r\n", "\r\n")]

    @Test(arguments: Self.mixed)
    func aPrivateNoteIsPrivate(first: String, second: String) {
        let source = "#+TITLE: Hello\(first)#+INTERNOTE_SHARING: private\(second)\(second)Body"
        #expect(NoteSharing(source: source) == .private)
        #expect(String(decoding: source.utf8.dropFirst(NoteHeader.end(of: source)), as: UTF8.self) == "Body")
        let drawer = ":PROPERTIES:\(first):ID: x\(second):END:\(first)#+INTERNOTE_SHARING: private\(second)Body\(first)"
        #expect(NoteSharing(source: drawer) == .private)
        #expect(String(decoding: drawer.utf8.dropFirst(NoteHeader.end(of: drawer)), as: UTF8.self) == "Body\(first)")
    }

    /// What can't be read as a value was still written to protect the note.
    @Test(arguments: ["private\u{2028}x", "public\u{85}x", "public\u{B}private", "\u{FEFF}public"])
    func anOddValueProtects(value: String) {
        #expect(NoteSharing(source: "#+INTERNOTE_SHARING: \(value)\nBody") == .private)
    }

    @Test(arguments: ["#+INTERNOTE_SHARING: private\nBody", ":PROPERTIES:\n:ID: x\n:END:\n#+INTERNOTE_SHARING: private\n"])
    func aByteOrderMarkHidesNothing(source: String) throws {
        let marked = "\u{FEFF}" + source
        #expect(NoteSharing(source: marked) == .private)
        #expect(NoteSharing(source: try TextSnapshot(marked).replacing(NoteSharing.setting(.public, in: marked)).string) == .public)
    }

    @Test(arguments: Self.endings)
    func changesKeepTheEndings(ending: String) throws {
        let source = "#+TITLE: Hello\(ending)#+FILETAGS: :a:\(ending)\(ending)Body\(ending)"
        let lines = NoteKeywordLines(source)
        #expect(lines.titles.map(\.value) == ["Hello"])
        #expect(NoteFileTags.mentions(in: source) == [Mention(kind: .tag, name: "a")])
        let marked = try TextSnapshot(source).replacing(NoteSharing.setting(.private, in: source)).string
        #expect(marked.utf8.elementsEqual("#+TITLE: Hello\(ending)#+FILETAGS: :a:\(ending)#+INTERNOTE_SHARING: private\(ending)\(ending)Body\(ending)".utf8) == true)
        #expect(try TextSnapshot(marked).replacing(NoteSharing.setting(nil, in: marked)).string.utf8.elementsEqual(source.utf8) == true)
        let titled = try TextSnapshot("Body\(ending)").replacing(NoteTitle.setting("T", in: "Body\(ending)")).string
        #expect(titled.utf8.elementsEqual("#+TITLE: T\(ending)Body\(ending)".utf8) == true)
        #expect(NoteKeywordLines(":PROPERTIES:\(ending):END:\(ending)x").drawerEnd == 12 + 5 + 2 * ending.utf8.count)
    }
}

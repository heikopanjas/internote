import IntertextText
import Testing

@testable import Internote

struct NoteFileTagsTests {
    static let drawer = ":PROPERTIES:\n:ID: x\n:END:\n"
    static let home = Mention(kind: .context, name: "home")

    @Test(arguments: [
        // A new line goes after the title, else after the drawer, else to the start.
        ("\(Self.drawer)#+TITLE: Einkauf\n\nMilch\n", "\(Self.drawer)#+TITLE: Einkauf\n#+FILETAGS: :@home:\n\nMilch\n"),
        ("\(Self.drawer)Text\n", "\(Self.drawer)#+FILETAGS: :@home:\nText\n"), ("* Kopf\n", "#+FILETAGS: :@home:\n* Kopf\n"), ("", "#+FILETAGS: :@home:\n"),
        ("#+TITLE: Ende", "#+TITLE: Ende\n#+FILETAGS: :@home:\n"),
        // An existing line gets it, contexts first, and the other tags stay as someone wrote them.
        ("#+filetags: :a:non-vegan:@b:\nText\n", "#+filetags: :@b:@home:a:non-vegan:\nText\n"), ("#+FILETAGS: @b a%c\n", "#+FILETAGS: :@b:@home:a%c:\n"),
        ("#+FILETAGS:\nText\n", "#+FILETAGS: :@home:\nText\n"),
        ("#+FILETAGS: :a:\n#+FILETAGS: :b:\n", "#+FILETAGS: :a:\n#+FILETAGS: :@home:b:\n"),
        // The note's own line endings stay.
        ("#+TITLE: x\r\nText\r\n", "#+TITLE: x\r\n#+FILETAGS: :@home:\r\nText\r\n"), ("#+FILETAGS: :a:\r\nText\r\n", "#+FILETAGS: :@home:a:\r\nText\r\n"),
        // The note has it already.
        ("#+FILETAGS: :@HOME:\n", "#+FILETAGS: :@HOME:\n")
    ])
    func addingChangesTheHeader(source: String, expected: String) throws {
        #expect(try TextSnapshot(source).replacing(NoteFileTags.adding(Self.home, to: source)).string == expected)
    }

    @Test(arguments: [
        ("#+TITLE: x\n#+FILETAGS: :@Home:a:\n\nText @home\n", "#+TITLE: x\n#+FILETAGS: :a:\n\nText @home\n"), ("#+FILETAGS: :@home:\n\nText\n", "\nText\n"),
        ("#+FILETAGS: :@home:\r\nText\r\n", "Text\r\n"), ("#+FILETAGS: :@home:a:\r\n", "#+FILETAGS: :a:\r\n"),
        ("#+FILETAGS: :@home:", ""), ("#+FILETAGS: :home:\n", "#+FILETAGS: :home:\n"), ("#+FILETAGS: :@home:\n#+FILETAGS: :b:@home:\n", "#+FILETAGS: :b:\n")
    ])
    func removingChangesTheHeader(source: String, expected: String) throws {
        #expect(try TextSnapshot(source).replacing(NoteFileTags.removing(Self.home, from: source)).string == expected)
    }

    /// The index, the header, and Trash agree about what a file's tags are, however another app wrote them.
    @Test(arguments: [
        ("@Trash foo", true), (":@Trash:foo:", true), ("foo\t@trash", true), (":@TRASH: :x:", true), ("@Trashed", false), ("Trash", false), ("x@Trash", false)
    ])
    func everyoneReadsTheSameTags(value: String, isTrashed: Bool) throws {
        let source = "#+FILETAGS: \(value)\nText\n"
        #expect(NoteRecordTests().record(source).isTrashed == isTrashed)
        #expect(NoteFileTags.mentions(in: source).contains(where: NoteTrash.mention.isSame) == isTrashed)
        let restored = try TextSnapshot(source).replacing(NoteFileTags.removing(NoteTrash.mention, from: source)).string
        #expect(NoteRecordTests().record(restored).isTrashed == false)
        #expect(NoteRecordTests().record(restored).tags == NoteRecordTests().record(source).tags)
    }

    @Test func linesCountAnywhereExceptInBlocks() {
        let source = "# x\n#+FILETAGS: :@home:a:\n#+FILETAGS: b\n\n#+begin_example\n#+FILETAGS: :x:\n#+TITLE: y\n#+end_example\n  #+FILETAGS: :c:\n"
        #expect(NoteFileTags.mentions(in: source).map(\.orgTag) == ["@home", "a", "b", "c"])
    }
}

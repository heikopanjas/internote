import Foundation
import IntertextText
import Testing

@testable import Internote

/// Blocks end only with their own name, and nothing in them is a keyword.
struct OrgBlocksTests {
    /// Which lines are in a block, as `x`, its borders as `|`, and all others as `.`.
    static func map(_ source: String) -> String {
        var blocks = OrgBlocks()
        return SourceLines(source).map { blocks.advance($0.text) == true ? "|" : blocks.isInside == true ? "x" : "." }.joined()
    }

    @Test(arguments: [
        ("a\n#+begin_src c\n#+end_example\nx\n#+end_src\nb", ".|xx|."), ("#+BEGIN_EXAMPLE\n#+begin_src\n#+END_EXAMPLE\nb", "|x|."),
        ("#+begin_quote\n#+begin_src\n#+end_quote\n#+end_src\n#+end_quote\nb", "||x||."),
        ("  #+Begin_Foo x\r\na\r\n  #+end_foo\r\nb", "|x|."), ("#+end_src\na", ".."), ("#+begin_src\na", "|x"), ("#+begin_\na", "..")
    ])
    func blocksEndWithTheirOwnName(source: String, map: String) {
        #expect(Self.map(source) == map)
    }

    @Test(arguments: ["\n", "\r\n", "\r"])
    func aPlaceIsInsideWhateverTheLineEndings(ending: String) {
        let text = ["prefix", "#+begin_src c", "@Home", "#+end_src", "@Work"].joined(separator: ending) as NSString
        #expect(OrgBlocks.isInside(text.range(of: "@Home").location, of: text) == true)
        #expect(OrgBlocks.isInside(text.range(of: "@Work").location, of: text) == false)
        #expect(OrgBlocks.isInside(0, of: text) == false)
        // So no name is taken out of code.
        #expect(Mention.canStart(in: text, at: text.range(of: "@Home").location) == false)
        #expect(Mention.canStart(in: text, at: text.range(of: "@Work").location) == true)
    }

    /// What looks like metadata in a block is literal, for lists as well as for changes.
    @Test(arguments: ["src text", "example", "export html", "quote"])
    func literalKeywordsStay(block: String) throws {
        let name = block.split(separator: " ")[0]
        let literal = "#+begin_\(block)\n#+end_other\n#+TITLE: literal\n#+FILETAGS: :@Trash:\n#+end_\(name)\n"
        #expect(NoteTitle.title(in: literal) == nil)
        #expect(NoteFileTags.mentions(in: literal).isEmpty == true)
        #expect(try TextSnapshot(literal).replacing(NoteTitle.setting("Neu", in: literal)).string == "#+TITLE: Neu\n" + literal)
        #expect(try TextSnapshot(literal).replacing(NoteFileTags.adding(NoteTrash.mention, to: literal)).string == "#+FILETAGS: :@Trash:\n" + literal)
        #expect(NoteFileTags.removing(NoteTrash.mention, from: literal).isEmpty == true)
        #expect(NoteRecordTests().record(literal).isTrashed == false)
        #expect(NoteRecordTests().record(literal).title.contains("literal") == false)
    }

    /// On paper there is what the screen shows: whole drawers and borders go, and what only looks like one stays.
    @Test func paperShowsWhatTheScreenShows() {
        let body = "\n:PROPERTIES:\n:Ä: y\n:END:\nText\n:PROPERTIES:\nkein Ende\n* H\n:PROPERTIES:\n:X: y\n:END:\n#+begin_src c\n:PROPERTIES:\n#+end_example\n#+end_src\nEnde\n"
        let text = body as NSString
        let removed = PrintedNote.unprinted(in: text)
        let shown = (0 ..< text.length).filter { removed.contains($0) == false }.map { text.substring(with: NSRange(location: $0, length: 1)) }.joined()
        #expect(shown == "\nText\n:PROPERTIES:\nkein Ende\n* H\n:PROPERTIES:\n#+end_example\nEnde\n")
    }
}

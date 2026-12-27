import Foundation
import Testing

@testable import Internote

/// Moving headings and list items. The caret and the selection are written into the source as `|`.
struct OutlineTests {
    /// The text after a move; nil when the caret isn't on a heading or list item. Without a neighbor it stays the same.
    static func move(_ marked: String, _ direction: Outline.Direction) -> String? {
        let parts = marked.components(separatedBy: "|").map { ($0 as NSString).length }
        let text = NSMutableString(string: marked.replacing("|", with: ""))
        let selection = NSRange(location: parts[0], length: parts.count > 2 ? parts[1] : 0)
        let outline = Outline(text)
        guard let entry = outline.entry(at: selection) else {
            return nil
        }
        guard let change = outline.moving(entry, direction, with: selection) else {
            return marked
        }
        text.replaceCharacters(in: change.range, with: change.replacement)
        if change.selection.length > 0 {
            text.insert("|", at: change.selection.upperBound)
        }
        text.insert("|", at: change.selection.location)
        return text as String
    }

    /// Each moves down to the second text, and up again to the exact bytes from before.
    @Test(arguments: [
        ("* A|\n* B\n", "* B\n* A|\n"),
        ("* |A\n* B", "* B\n* |A"),
        ("* A|\r\ntext\r\n* B\r\n", "* B\r\n* A|\r\ntext\r\n"),
        ("intro\n* A|\ntext\n** A1\n- x\n\n* B\nmore\n** B1\n* C\n", "intro\n* B\nmore\n** B1\n\n* A|\ntext\n** A1\n- x\n* C\n"),
        ("* P\n** A|\n*** A1\n** B\n* Q\n", "* P\n** B\n** A|\n*** A1\n* Q\n"),
        ("* A|\n\n\n* B\n\n* C", "* B\n\n\n* A|\n\n* C"),
        // Deeper by more than one level is still below.
        ("* P\n** A|\n**** deep\n** B\n", "* P\n** B\n** A|\n**** deep\n"),
        // A heading without text.
        ("**|\n** B\n", "** B\n**|\n"),
        ("- a|\n- b\n", "- b\n- a|\n"),
        ("- a|\n- b", "- b\n- a|"),
        ("- [ ] ä🙂|\n  more\n\n  even more\n  - deep\n- [X] b\n  c\n", "- [X] b\n  c\n- [ ] ä🙂|\n  more\n\n  even more\n  - deep\n"),
        ("- p\n  - a|\n  - b\n- q\n", "- p\n  - b\n  - a|\n- q\n"),
        ("- p\n\t- a|\n        - b\n", "- p\n        - b\n\t- a|\n"),
        (" * a|\n + b\n", " + b\n * a|\n"),
        ("- a|\n\n- b\ntext\n", "- b\n\n- a|\ntext\n"),
        // The numbers stay in place, with the counter.
        ("1. a|\n2. b\n3. c\n", "1. b\n2. a|\n3. c\n"),
        ("9. a|\n10. b\n", "9. b\n10. a|\n"),
        ("5. [@5] a|\n6) b\n", "5. [@5] b\n6) a|\n"),
        ("1. a|\n- b\n", "- b\n1. a|\n"),
        ("1. |a b| c\n2. d\n", "1. d\n2. |a b| c\n"),
        // Text in a block is no heading and no list item.
        ("* A|\n#+begin_src org\n* code\n#+end_src\n* B\n", "* B\n* A|\n#+begin_src org\n* code\n#+end_src\n"),
        ("- a|\n  #+BEGIN_SRC sh -x\n- code\n  #+end_example\n  #+END_SRC\n- b\n", "- b\n- a|\n  #+BEGIN_SRC sh -x\n- code\n  #+end_example\n  #+END_SRC\n"),
        // A block that never ends is only text.
        ("* A|\n#+begin_src\n* B\n", "* B\n* A|\n#+begin_src\n"),
        ("#+begin_quote\n- a|\n- b\n#+end_quote\n", "#+begin_quote\n- b\n- a|\n#+end_quote\n")
    ])
    func movesDownAndUpAgain(before: String, after: String) {
        #expect(Self.move(before, .down) == after)
        #expect(Self.move(after, .up) == before)
    }

    @Test(arguments: [
        "* A|\n", "* P\n** A|\n* Q\n** B\n", "** A|\n* B\n", "- a|\n", "- a|\ntext\n- b\n", "- a|\n\n\n- b\n", "- p\n  - a|\n  text\n  - b\n",
        "- a|\n* H\n- b\n", "- p\n  - a|\n- q\n", "- a|\n#+begin_src\n#+end_src\n- b\n"
    ])
    func withoutANeighborNothingHappens(text: String) {
        #expect(Self.move(text, .down) == text)
        #expect(Self.move(text, .up) == text)
    }

    @Test(arguments: [
        "|", "text|", "* A\ntext|\n* B\n", "- a\n  more|\n- b\n", "*bold*|\n", "* |A\n* |B\n", "-a|\n", "1a.|\n", "#+begin_src\n- a|\n- b\n#+end_src\n", "* A\n|\n* B\n", "- a\n|"
    ])
    func elsewhereTheKeysAreFree(text: String) {
        #expect(Self.move(text, .down) == nil)
        #expect(Self.move(text, .up) == nil)
    }

    @Test func aCaretInTheNumberStaysInIt() {
        #expect(Self.move("9. b\n1|0. a\n", .up) == "9|. a\n10. b\n")
        #expect(Self.move("9. b\n10|. a\n", .up) == "9.| a\n10. b\n")
        #expect(Self.move("9. b\n|10. a\n", .up) == "|9. a\n10. b\n")
    }

    @Test func linesKnowHowFarInTheyAre() {
        let lines = OutlineLine.lines(of: "** A\r\n \n\t- [ ] b\n  12) c\n   d\n #+End_Src")
        #expect(lines.map(\.kind.level) == [2, 0, 8, 2, 3, 1])
        #expect(lines.map(\.end) == [4, 7, 16, 24, 29, 40])
        #expect(lines.last?.kind == .blockBorder(column: 1, isStart: false, name: "src"))
    }

    @Test func aLongNoteIsReadQuickly() throws {
        let part = "* Heading\nSome text of a paragraph that goes on for a while.\n#+begin_src\n- [ ] an item\n  - below\n1. one\n\n"
        let text = String(repeating: part, count: 100 * 1_024 / part.utf8.count) as NSString
        var durations: [Duration] = []
        for _ in 0 ..< 3 {
            let start = ContinuousClock.now
            let outline = Outline(text)
            durations.append(ContinuousClock.now - start)
            #expect(outline.entries.count > 3_000)
        }
        #expect(try #require(durations.min()) < .milliseconds(100))
        // Nor does it take longer when no block ends.
        let start = ContinuousClock.now
        #expect(Outline(String(repeating: "#+begin_src\n", count: 8_000) as NSString).entries.isEmpty == true)
        #expect(ContinuousClock.now - start < .milliseconds(500))
    }
}

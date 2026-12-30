import Foundation
import Testing

@testable import Internote

struct HeadingDrawersTests {
    static let drawer = ":PROPERTIES:\n:ID: x\n:END:\n"

    /// The text without the lines that are left out.
    func shown(_ text: String) -> String {
        let result = NSMutableString(string: text)
        for drawer in HeadingDrawers(in: text as NSString).drawers.reversed() {
            result.deleteCharacters(in: drawer.hidden)
        }
        return result as String
    }

    @Test(arguments: [
        ("* A\n\(Self.drawer)Text\n", "* A\nText\n"), ("a\n** B :tag:\n\(Self.drawer)* C\n\(Self.drawer)", "a\n** B :tag:\n* C\n"),
        ("* A\nSCHEDULED: <2026-12-29>\n\(Self.drawer)b", "* A\nSCHEDULED: <2026-12-29>\nb"), ("* A\r\n:PROPERTIES:\r\n:ID: x\r\n:END:\r\nb", "* A\r\nb"),
        ("* A\n  :properties:\n  :ID: x\n  :header-args:sh: y\n  :EMPTY:\n  :end:\nb", "* A\nb"), ("*\n:PROPERTIES:\n:END:", "*\n"),
        ("* A\n\(Self.drawer)#+BEGIN_SRC org\n* B\n\(Self.drawer)#+END_SRC\n", "* A\n#+BEGIN_SRC org\n* B\n\(Self.drawer)#+END_SRC\n")
    ])
    func drawersBelowHeadingsAreLeftOut(text: String, shown: String) {
        #expect(self.shown(text) == shown)
    }

    @Test(arguments: [
        // Below text, after a blank line, without an end, with other text in it, and at the start of the file.
        "a\n\(Self.drawer)", "* A\n\n\(Self.drawer)", "* A\n:PROPERTIES:\n:ID: x\nb", "* A\n:PROPERTIES:\nb\n:END:\n", Self.drawer, "*A*\n\(Self.drawer)",
        "* A\nx :PROPERTIES:\n:END:\n", "DEADLINE: <2026-12-29>\n\(Self.drawer)", "b\nDEADLINE: <2026-12-29>\n\(Self.drawer)", "* A\n:PROPERTIES:",
        // Source code only looks like org.
        "#+BEGIN_SRC org\n* A\n\(Self.drawer)#+END_SRC\n"
    ])
    func everythingElseShows(text: String) {
        #expect(self.shown(text) == text)
    }

    @Test func placesInDrawersAreFound() throws {
        let text = "* A\n\(Self.drawer)b\n** C\nCLOSED: x\n\(Self.drawer)" as NSString
        let drawers = HeadingDrawers(in: text)
        #expect(drawers.isEmpty == false)
        #expect(drawers.drawers.count == 2)
        #expect([3, 4, 10, 29, 30].map(drawers.hidesLine) == [false, true, true, true, false])
        #expect(drawers.drawer(hiding: 4, in: text.length) == drawers.drawers[0])
        #expect(drawers.drawer(hiding: 30, in: text.length) == nil)
        // No line shows after a drawer that ends the text.
        #expect(drawers.drawer(hiding: text.length, in: text.length) == drawers.drawers[1])
        #expect(drawers.drawer(below: 2) == drawers.drawers[0])
        #expect(drawers.drawer(below: 30) == nil)
        #expect(drawers.drawer(below: 40) == drawers.drawers[1])
        #expect(HeadingDrawers().hidesLine(at: 0) == false)
        #expect(HeadingDrawers.drawer(endingAt: 30, in: text) == drawers.drawers[0])
        #expect(HeadingDrawers.drawer(endingAt: 32, in: text) == nil)
        #expect(HeadingDrawers.drawer(endingAt: 26, in: text) == nil)
    }

    /// Following a change gives what reading the text anew does.
    @Test(arguments: [
        ("a|b\n* A\n\(Self.drawer)c\n", "x"), ("* A\n\(Self.drawer)c|d\n* B\n\(Self.drawer)", "xy"), ("* A|\n\(Self.drawer)c\n", "x"), ("* A\n\(Self.drawer)|c\n", "x"),
        ("|* A\n\(Self.drawer)", "x"), ("* A\n|\(Self.drawer)", "\n"), ("* A\nCL|OSED: x\n\(Self.drawer)", "x"), ("* A\n:PROPERTIES:\n:ID|: x\n:END:\n", " ")
    ])
    func drawersFollowTheText(marked: String, typed: String) {
        let parts = marked.components(separatedBy: "|")
        let location = (parts[0] as NSString).length
        let edited = NSRange(location: location, length: (typed as NSString).length)
        let text = parts.joined(separator: typed) as NSString
        #expect(HeadingDrawers(in: parts.joined() as NSString).following(edited, changeInLength: edited.length, in: text) == HeadingDrawers(in: text))
        // And back.
        let old = parts.joined() as NSString
        #expect(HeadingDrawers(in: text).following(NSRange(location: location, length: 0), changeInLength: -edited.length, in: old) == HeadingDrawers(in: old))
    }

    @Test(arguments: [
        ("* A\n:PROPERTIES:\n:ID: x\n:END:\nb", "* A\nb"), ("* A\n:PROPERTIES:\n:ID:       x\n:CUSTOM_ID: c\n:END:\nb", "* A\n:PROPERTIES:\n:CUSTOM_ID: c\n:END:\nb"),
        ("* A\n:PROPERTIES:\n:ID: new\n:END:\nb", "* A\n:PROPERTIES:\n:ID: new\n:END:\nb"), (":PROPERTIES:\n:ID: x\n:END:\nb", ":PROPERTIES:\n:ID: x\n:END:\nb"),
        ("* A\n:PROPERTIES:\n:ID: x\n:END:\n* B\n:PROPERTIES:\n:id: x\n:END:", "* A\n* B\n"), ("Text", "Text")
    ])
    func copiesLoseTheirID(text: String, copy: String) {
        #expect(HeadingDrawers.removingIDs(from: text) { $0 == "x" } == copy)
    }

    /// Whatever the line endings are, and also when the pasted text has an ID twice itself.
    @Test(arguments: ["\n", "\r\n", "\r"])
    func copiesLoseTheirIDWhateverTheLineEndings(ending: String) {
        func text(_ lines: String...) -> String {
            return lines.joined(separator: ending)
        }
        let known = text("* A", ":PROPERTIES:", ":ID: x", ":X: y", ":END:", "b")
        #expect(HeadingDrawers.removingIDs(from: known) { $0 == "x" }.isIdentical(to: text("* A", ":PROPERTIES:", ":X: y", ":END:", "b")) == true)
        let twice = text("* A", ":PROPERTIES:", ":ID: n", ":END:", "* B", ":PROPERTIES:", ":ID: n", ":END:", "b")
        #expect(HeadingDrawers.removingIDs(from: twice) { _ in false }.isIdentical(to: text("* A", ":PROPERTIES:", ":ID: n", ":END:", "* B", "b")) == true)
        let code = text("#+begin_src org", "* A", ":PROPERTIES:", ":ID: x", ":END:", "#+end_src")
        #expect(HeadingDrawers.removingIDs(from: code) { _ in true }.isIdentical(to: code) == true)
    }

    @Test func aHeadingWithOnlyADrawerHasNothingToFold() throws {
        for (text, folds) in [("* A\n\(Self.drawer)", false), ("* A\n\(Self.drawer)b\n", true), ("* A\n\(Self.drawer)** B\n", true), ("* A\nb\n", true), ("* A", false)] {
            let outline = Outline(text as NSString)
            #expect((outline.foldableBody(of: try #require(outline.entries.first)) != nil) == folds, "\(text)")
        }
    }
}

import Foundation
import IntertextText
import Testing

@testable import Internote

struct NoteTitleTests {
    static let drawer = ":PROPERTIES:\n:ID: x\n:END:\n"

    @Test(arguments: [
        ("\(Self.drawer)#+TITLE: Alt\n#+FILETAGS: :a:\n\nText\n", "\(Self.drawer)#+TITLE: Neu\n#+FILETAGS: :a:\n\nText\n"),
        ("#+title:   Alt  \nText", "#+title: Neu\nText"), ("#+TITLE:\n", "#+TITLE: Neu\n"), ("#+TITLE: Neu\n", "#+TITLE: Neu\n"),
        // A new line goes after the drawer, else to the start; an example is no title.
        ("\(Self.drawer)#+FILETAGS: :a:\n", "\(Self.drawer)#+TITLE: Neu\n#+FILETAGS: :a:\n"), ("* Kopf\n", "#+TITLE: Neu\n* Kopf\n"), ("", "#+TITLE: Neu\n"),
        (":PROPERTIES:\n:END:", ":PROPERTIES:\n:END:\n#+TITLE: Neu\n"),
        ("#+begin_example\n#+TITLE: x\n#+end_example\n", "#+TITLE: Neu\n#+begin_example\n#+TITLE: x\n#+end_example\n"),
        // The last line counts.
        ("#+TITLE: a\n#+TITLE: b\n", "#+TITLE: a\n#+TITLE: Neu\n")
    ])
    func settingChangesTheTitleLine(source: String, expected: String) throws {
        #expect(try TextSnapshot(source).replacing(NoteTitle.setting(" Neu\n", in: source)).string == expected)
    }

    @Test func anEmptyTitleKeepsItsLine() throws {
        #expect(try TextSnapshot("#+TITLE: Alt\n\nText").replacing(NoteTitle.setting("", in: "#+TITLE: Alt\n\nText")).string == "#+TITLE:\n\nText")
        #expect(NoteTitle.setting(" ", in: "Text").isEmpty == true)
    }
}

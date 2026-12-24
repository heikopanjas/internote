import Testing

@testable import Internote

struct NoteHeaderTests {
    @Test(arguments: [
        (":PROPERTIES:\n:ID: x\n:END:\n#+TITLE: Einkauf\n#+FILETAGS: :a:\n\n\nText\n", 61),
        (":properties:\n:END:\nText\n", 19),
        ("#+TITLE: Leer", 13),
        ("#+TITLE: Leer\n", 14),
        ("#+TITLE: Leer\r\n\r\nText", 17),
        (":PROPERTIES:\n:ID: x\nText\n", 0),
        ("Text\n#+TITLE: spät\n", 0),
        ("\n#+TITLE: x\n", 0),
        ("", 0),
        // Blocks, transclusions, and what describes the element below are text.
        ("#+begin_src c\nint x;\n#+end_src\n", 0), ("#+BEGIN_QUOTE\nq\n#+END_QUOTE\n", 0), ("#+begin_example\n: x\n#+end_example\n", 0),
        ("#+TITLE: T\n\n#+begin_quote\nq\n#+end_quote\n", 12), ("#+TITLE: T\n#+NAME: x\n#+begin_src c\n#+end_src\n", 11),
        ("#+title: T\n#+attr_html: :width 1\nText\n", 11), ("#+transclude: [[id:x]]\n", 0), ("#+LANGUAGE: de\n#+STARTUP: x\nText\n", 28), ("#+ x: y\n", 0)
    ])
    func findsTheEndOfTheHeader(source: String, end: Int) {
        #expect(NoteHeader.end(of: source) == end)
    }
}

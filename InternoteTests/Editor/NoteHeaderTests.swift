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
        ("", 0)
    ])
    func findsTheEndOfTheHeader(source: String, end: Int) {
        #expect(NoteHeader.end(of: source) == end)
    }
}

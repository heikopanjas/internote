import IntertextText
import Testing

@testable import Internote

struct NoteTrashTests {
    static let drawer = ":PROPERTIES:\n:ID: x\n:END:\n"

    func marked(_ source: String, title: String?) throws -> String {
        return try TextSnapshot(source).replacing([NoteTrash.marking(source, title: title, shownTitle: "Shown")]).string
    }

    @Test(arguments: [
        ("\(Self.drawer)#+TITLE: Einkauf @home\n\nMilch\n", "Einkauf @home", "\(Self.drawer)#+TITLE: Einkauf @home @Trash\n\nMilch\n"),
        ("#+title: Büro  \nText", "Büro", "#+title: Büro @Trash  \nText"), ("#+TITLE: Ende", "Ende", "#+TITLE: Ende @Trash"),
        ("#+TITLE: Alt\n#+TITLE: Neu\n", "Neu", "#+TITLE: Alt\n#+TITLE: Neu @Trash\n"), ("#+TITLE:\nText\n", nil, "#+TITLE: Shown @Trash\nText\n"),
        ("#+TITLE: \nText\n", "", "#+TITLE: Shown @Trash\nText\n"), ("* Kopf\n", nil, "#+TITLE: Shown @Trash\n* Kopf\n"),
        ("\(Self.drawer)Text\n", nil, "\(Self.drawer)#+TITLE: Shown @Trash\nText\n"), (":PROPERTIES:\n:END:", nil, ":PROPERTIES:\n:END:\n#+TITLE: Shown @Trash\n"),
        ("", nil, "#+TITLE: Shown @Trash\n")
    ])
    func deletedNotesGetTheContextInTheirTitle(source: String, title: String?, expected: String) throws {
        #expect(try self.marked(source, title: title) == expected)
    }

    @Test(arguments: [
        ("#+TITLE: Einkauf @home @Trash\n\nMilch\n", "#+TITLE: Einkauf @home\n\nMilch\n"), ("#+TITLE: Büro  @trash\nÄpfel @TRASH, @Trashy\n", "#+TITLE: Büro\nÄpfel, @Trashy\n"),
        ("Nichts #Trash\n", "Nichts #Trash\n")
    ])
    func puttingBackRemovesTheContext(source: String, expected: String) throws {
        #expect(try TextSnapshot(source).replacing(NoteTrash.unmarking(source)).string == expected)
    }
}

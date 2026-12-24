import Foundation
import IntertextCore
import IntertextNormalize
import IntertextOrg
import Testing

@testable import Internote

struct NoteRecordTests {
    static let dates = NoteFileDates(created: Date(timeIntervalSince1970: 1_000), modified: Date(timeIntervalSince1970: 2_000))

    static let sample = """
        :PROPERTIES:
        :ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10
        :CREATED:  [2026-12-20 Sun 15:27]
        :END:
        #+TITLE: Wochenendeinkauf
        #+CATEGORY: Haushalt
        #+FILETAGS: :einkauf:wochenende:

        - [ ] Milch
        - [X] Brot
        - [ ] Kartoffeln, 2 kg

        """

    func record(_ source: String, path: String = "20261220T152700-note.org") -> NoteRecord {
        let document = Normalizer().normalize(org: OrgParser().syntaxTree(source)).document
        return NoteRecord(path: path, document: document, dates: Self.dates, diskVersion: "v1")
    }

    @Test func sampleNoteBecomesItsRecord() {
        let record = self.record(Self.sample)
        #expect(record.path == "20261220T152700-note.org")
        #expect(record.id == "3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10")
        #expect(record.title == "Wochenendeinkauf")
        #expect(record.contexts == ["Haushalt"])
        #expect(record.tags == ["einkauf", "wochenende"])
        #expect(record.created == OrgTimestamp.date(from: "[2026-12-20 Sun 15:27]"))
        #expect(record.modified == Self.dates.modified)
        #expect(record.diskVersion == "v1")
        #expect(record.body == "Milch\nBrot\nKartoffeln, 2 kg")
        #expect(record.todos.map(\.text) == ["Milch", "Brot", "Kartoffeln, 2 kg"])
        #expect(record.todos.map(\.state) == [.open, .done, .open])
        #expect(record.openTodos == 2)
        #expect(record.doneTodos == 1)
        let offset = Self.sample.utf8.distance(from: Self.sample.startIndex, to: Self.sample.range(of: "[ ] Milch")?.lowerBound ?? Self.sample.endIndex)
        #expect(record.todos.first?.offset == offset)
    }

    @Test(arguments: [
        ("#+TITLE:  \n* Heading title\nText", "Heading title"), ("First line\nSecond", "First line"), ("", "20261220T152700-note"),
        ("#+CATEGORY: x\n", "20261220T152700-note")
    ])
    func titleFallsBackInOrder(source: String, title: String) {
        #expect(self.record(source).title == title)
    }

    @Test(arguments: [
        ("#+FILETAGS: :@Trash:\n", true), ("#+FILETAGS: :@trash:x:\n#+CATEGORY: Trash\n", true), ("#+CATEGORY: Trash\n", false), ("* Kopf :@Trash:\n", false),
        ("#+FILETAGS: :Trash:\n", false)
    ])
    func onlyTheFileTagDeletes(source: String, isTrashed: Bool) {
        let record = self.record(source)
        #expect(record.isTrashed == isTrashed)
        // The name never shows up as an ordinary context, where it couldn't be told from the Trash.
        #expect(record.contexts.isEmpty == true)
    }

    @Test func emptyCategoryIsInbox() {
        #expect(self.record("#+CATEGORY:   \nText\n").contexts.isEmpty == true)
        #expect(self.record("Text\n").contexts.isEmpty == true)
        #expect(self.record("#+CATEGORY:  Arbeit \nText\n").contexts == ["Arbeit"])
    }

    @Test func headingTagsJoinFileTagsWithoutRepeats() {
        let record = self.record("#+FILETAGS: :Work:\n* A :work:urgent:\n* B :Urgent:home:\n")
        #expect(record.tags == ["Work", "urgent", "home"])
    }

    @Test func contextsAndTagsComeFromOrgTagsOnly() {
        let record = self.record("#+TITLE: Milch @home #shopping\n#+CATEGORY: Haushalt\n#+FILETAGS: :@Büro:Einkauf:non-vegan:\n\n* Plan :@garten:x:\nText @anna #einkauf\n")
        #expect(record.title == "Milch @home #shopping")
        #expect(record.contexts == ["Büro", "Haushalt", "garten"])
        #expect(record.tags == ["Einkauf", "non_vegan", "x"])
    }

    @Test func todoHeadingsAndNestedChecklistsAreTodos() {
        let source = "* TODO Call back\n* DONE Pay\n* NEXT Plan\n- [-] Groceries\n  - [X] Bread\n  - [ ]\n- plain\n"
        let record = self.record(source)
        #expect(record.todos.map(\.text) == ["Call back", "Pay", "Groceries", "Bread", ""])
        #expect(record.todos.map(\.state) == [.open, .done, .partial, .done, .open])
        #expect(record.todos.first?.offset == 2)
        #expect(record.todos[1].offset == source.utf8.distance(from: source.startIndex, to: source.range(of: "DONE")?.lowerBound ?? source.endIndex))
    }

    @Test func checkboxItemWithOnlyASublistHasNoText() {
        let record = self.record("- [ ]\n  - [X] child\n")
        #expect(record.todos.map(\.text) == ["", "child"])
    }

    @Test func missingCreatedPropertyUsesTheFileDate() {
        #expect(self.record("Text\n").created == Self.dates.created)
        #expect(self.record(":PROPERTIES:\n:CREATED: someday\n:END:\nText\n").created == Self.dates.created)
    }

    @Test func quotedChecklistsCountToo() {
        let item = ListItem(
            blocks: [.paragraph(Paragraph(inlines: [.text("Quoted"), .lineBreak(nil), .text("@there")]))], checkbox: .unchecked,
            checkboxSpan: SourceSpan(start: SourceLocation(utf8Offset: 4, line: 1, column: 5), end: SourceLocation(utf8Offset: 7, line: 1, column: 8)))
        let document = Document(blocks: [.quote([.list(ListBlock(kind: .unordered, items: [item]))]), .thematicBreak(nil)])
        let record = NoteRecord(path: "q.md", document: document, dates: Self.dates, diskVersion: "v")
        #expect(record.todos == [NoteTodo(offset: 4, text: "Quoted @there", state: .open)])
        #expect(record.title == "Quoted @there")
    }
}

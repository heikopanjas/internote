import AppKit
import Testing

@testable import Internote

@MainActor
struct NoteListViewControllerTests {
    static let now = Date(timeIntervalSince1970: 1_000_000)
    static let first = NoteSummary(
        path: "a.org", title: "Einkauf", context: "Haushalt", tags: ["einkauf", "woche"], modified: Self.now.addingTimeInterval(-3_600), openTodos: 1,
        doneTodos: 2, excerpt: "Milch")
    static let second = NoteSummary(path: "b.org", title: "Idee", context: nil, tags: [], modified: Self.now, openTodos: 0, doneTodos: 0, excerpt: "")
    static let todos = [
        OpenTodo(path: "a.org", noteTitle: "Einkauf", todo: NoteTodo(offset: 10, text: "Milch", state: .open)),
        OpenTodo(path: "a.org", noteTitle: "Einkauf", todo: NoteTodo(offset: 20, text: "Obst", state: .partial)),
        OpenTodo(path: "b.org", noteTitle: "Woche", todo: NoteTodo(offset: 2, text: "Anrufen", state: .open))
    ]

    func make() -> NoteListViewController {
        let list = NoteListViewController()
        list.now = { Self.now }
        return list
    }

    @Test func notesShowTitleExcerptAndDetails() throws {
        let list = self.make()
        list.show(notes: [Self.first, Self.second])
        #expect(list.tableView.numberOfRows == 2)
        let cell = try #require(list.tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NoteCellView)
        #expect(cell.titleLabel.stringValue == "Einkauf")
        #expect(cell.excerptLabel.stringValue == "Milch")
        #expect(cell.detailsLabel.stringValue.hasPrefix("Haushalt · #einkauf #woche · 2/3 · ") == true)
        #expect(list.tableView(list.tableView, heightOfRow: 0) == NoteListViewController.rowHeight)
        #expect(NoteCellView(coder: NSCoder()) == nil)
    }

    @Test func openItemsAreGroupedUnderTheirNotes() throws {
        let list = self.make()
        list.show(todos: Self.todos)
        #expect(list.rows.map(\.path) == ["a.org", "a.org", "a.org", "b.org", "b.org"])
        #expect(list.tableView(list.tableView, isGroupRow: 0) == true)
        #expect(list.tableView(list.tableView, isGroupRow: 1) == false)
        #expect(list.tableView(list.tableView, shouldSelectRow: 0) == false)
        #expect(list.tableView(list.tableView, shouldSelectRow: 1) == false)
        #expect(list.tableView(list.tableView, heightOfRow: 1) < NoteListViewController.rowHeight)
        #expect((list.tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NSTextField)?.stringValue == "Einkauf")
        let partial = try #require(list.tableView.view(atColumn: 0, row: 2, makeIfNecessary: true) as? NSButton)
        #expect(partial.title == "Obst")
        #expect(partial.state == .mixed)
    }

    @Test func tickingACheckboxReportsItsItem() throws {
        let list = self.make()
        var toggled: [OpenTodo] = []
        list.onToggle = { toggled.append($0) }
        list.show(todos: Self.todos)
        let checkbox = try #require(list.tableView.view(atColumn: 0, row: 1, makeIfNecessary: true) as? NSButton)
        #expect(checkbox.state == .off)
        checkbox.performClick(nil)
        let group = NSButton()
        group.tag = 0
        list.toggle(group)
        #expect(toggled == [Self.todos[0]])
    }

    @Test func selectionFollowsTheNoteAcrossReloads() {
        let list = self.make()
        var selected: [String?] = []
        list.onSelect = { selected.append($0?.path) }
        list.show(notes: [Self.first, Self.second])
        list.tableView.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        list.show(notes: [Self.second, Self.first])
        #expect(list.selectedNote?.path == "b.org")
        #expect(list.tableView.selectedRow == 0)
        list.show(notes: [Self.first])
        #expect(list.selectedNote == nil)
        #expect(selected.last == .some(nil))
    }

    @Test func deleteSendsTheSelectedNote() throws {
        let list = self.make()
        var deleted: [String] = []
        list.onDelete = { deleted.append($0) }
        list.show(notes: [Self.first])
        let deleteItem = NSMenuItem(title: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        #expect(list.validateMenuItem(deleteItem) == false)
        list.delete(nil)
        list.tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        #expect(list.validateMenuItem(deleteItem) == true)
        #expect(list.validateMenuItem(NSMenuItem(title: "Other", action: #selector(NSText.copy(_:)), keyEquivalent: "")) == true)
        let backspace = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\u{7F}",
                charactersIgnoringModifiers: "\u{7F}", isARepeat: false, keyCode: 51))
        list.tableView.keyDown(with: backspace)
        #expect(deleted == ["a.org"])
        let letter = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "x",
                charactersIgnoringModifiers: "x", isARepeat: false, keyCode: 7))
        list.tableView.keyDown(with: letter)
        #expect(deleted == ["a.org"])
    }

    @Test func excerptsBoldTheirMatches() {
        let font = NSFont.systemFont(ofSize: 11)
        let marked = "\(NoteSummary.matchStart)Brot\(NoteSummary.matchEnd) holen \(NoteSummary.matchStart)dann"
        let excerpt = NoteRowText.excerpt(marked, font: font)
        #expect(excerpt.string == "Brot holen dann")
        let boldFont = excerpt.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(boldFont?.fontDescriptor.symbolicTraits.contains(.bold) == true)
        #expect(excerpt.attribute(.font, at: 5, effectiveRange: nil) as? NSFont == font)
        #expect(excerpt.attribute(.font, at: 11, effectiveRange: nil) as? NSFont == font)
    }

    @Test func detailsLeaveOutWhatANoteLacks() {
        let details = NoteRowText.details(of: Self.second, now: Self.now, locale: Locale(identifier: "en_US"))
        #expect(details.contains("·") == false)
        #expect(NoteRowText.details(of: Self.second, now: Self.now).isEmpty == false)
    }

    @Test func placeholderShowsTheSelectedTitle() {
        let pane = NotePlaceholderViewController()
        pane.show(Self.first)
        #expect(pane.label.stringValue == "Einkauf")
        pane.show(nil)
        #expect(pane.label.stringValue == "No Note Selected")
    }
}

import AppKit
import Testing

@testable import Internote

@MainActor
struct MainWindowControllerTests {
    let folder: TemporaryFolder

    init() throws {
        self.folder = try TemporaryFolder()
    }

    func store() async throws -> NoteIndexStore {
        let store = try NoteIndexStore(url: self.folder.url.appending(path: "index.sqlite"))
        try await store.upsert(NoteIndexStoreTests.shopping)
        try await store.upsert(NoteIndexStoreTests.meeting)
        try await store.upsert(NoteIndexStoreTests.idea)
        return store
    }

    func make() -> MainWindowController {
        return MainWindowController(reloadDelay: .milliseconds(1))
    }

    @Test func windowStartsHiddenWithThreePanes() throws {
        let controller = self.make()
        #expect(controller.window.isVisible == false)
        #expect(controller.window.title == "Internote")
        #expect(controller.window.contentMinSize == MainWindowController.minimumSize)
        let split = try #require(controller.window.contentViewController as? NSSplitViewController)
        #expect(split.splitViewItems.map(\.viewController) == [controller.sidebar, controller.list, controller.notePane])
        #expect(split.splitViewItems.first?.behavior == .sidebar)
    }

    @Test func toolbarHasNewNoteAndSearch() throws {
        let controller = self.make()
        let toolbar = try #require(controller.window.toolbar)
        #expect(controller.toolbarAllowedItemIdentifiers(toolbar).contains(MainWindowController.newNoteItem) == true)
        #expect(controller.toolbar(toolbar, itemForItemIdentifier: MainWindowController.searchItem, willBeInsertedIntoToolbar: true) === controller.search)
        let newNote = try #require(controller.toolbar(toolbar, itemForItemIdentifier: MainWindowController.newNoteItem, willBeInsertedIntoToolbar: true))
        #expect(newNote.action == #selector(MainWindowController.newNote(_:)))
        #expect(newNote.target === controller)
    }

    @Test func withoutAnIndexTheWindowIsEmpty() async {
        let controller = self.make()
        await controller.reload()
        #expect(controller.sidebar.nodes.count == 1)
        #expect(controller.list.rows.isEmpty == true)
    }

    @Test func indexFillsTheSidebarAndTheList() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        await controller.reloadTask?.value
        #expect(controller.sidebar.nodes.map(\.children.count) == [3, 2, 3])
        #expect(controller.list.rows.map(\.path) == [NoteIndexStoreTests.shopping.path, NoteIndexStoreTests.meeting.path, NoteIndexStoreTests.idea.path])
    }

    @Test func openTodosListTheItemsUnlessSearching() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        await controller.reloadTask?.value
        controller.sidebar.outlineView.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
        await controller.reloadTask?.value
        #expect(controller.list.rows.count == 4)
        controller.search.searchField.stringValue = "muller"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        await controller.reloadTask?.value
        #expect(controller.list.rows.map(\.path) == [NoteIndexStoreTests.meeting.path])
    }

    @Test func searchNarrowsTheSelection() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        await controller.reloadTask?.value
        controller.search.searchField.stringValue = "brot"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        await controller.reloadTask?.value
        #expect(controller.list.rows.count == 3)
        #expect(controller.searchText == "brot")
    }

    @Test func changesUntilTheReloadJoinIt() async throws {
        let controller = self.make()
        controller.store = try await self.store()
        let first = controller.reloadTask
        controller.scheduleReload()
        #expect(controller.reloadTask == first)
        await first?.value
        #expect(controller.reloadTask == nil)
    }

    @Test func closedIndexShowsNothing() async throws {
        let controller = self.make()
        let store = try await self.store()
        await store.close()
        controller.store = store
        await controller.reloadTask?.value
        #expect(controller.list.rows.isEmpty == true)
        controller.sidebar.outlineView.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
        await controller.reloadTask?.value
        #expect(controller.list.rows.isEmpty == true)
    }

    @Test func newNoteStartsInTheSelectedContext() async throws {
        let controller = self.make()
        var contexts: [String?] = []
        controller.onNewNote = { contexts.append($0) }
        controller.store = try await self.store()
        await controller.reloadTask?.value
        controller.newNote(nil)
        controller.sidebar.outlineView.selectRowIndexes(IndexSet(integer: 5), byExtendingSelection: false)
        controller.newNote(nil)
        #expect(contexts == [nil, "Arbeit"])
    }

    @Test func listEventsReachTheOwner() async throws {
        let controller = self.make()
        var toggled: [OpenTodo] = []
        var deleted: [String] = []
        controller.onToggle = { toggled.append($0) }
        controller.onDelete = { deleted.append($0) }
        let todo = OpenTodo(path: "a.org", noteTitle: "A", todo: NoteTodo(offset: 1, text: "x", state: .open))
        controller.list.onToggle(todo)
        controller.list.onDelete("a.org")
        controller.list.onSelect(NoteListViewControllerTests.first)
        #expect(toggled == [todo])
        #expect(deleted == ["a.org"])
        #expect(controller.notePane.label.stringValue == "Einkauf")
    }

    @Test func searchFocusOpensTheWindowAndClosingIsReported() {
        let controller = self.make()
        var closed = 0
        controller.onClose = { closed += 1 }
        controller.focusSearch()
        #expect(controller.window.isVisible == true)
        controller.window.performClose(nil)
        #expect(closed == 1)
    }

    @Test func defaultCallbacksDoNothing() {
        let controller = self.make()
        controller.onClose()
        controller.onNewNote(nil)
        controller.onToggle(OpenTodo(path: "a", noteTitle: "a", todo: NoteTodo(offset: 0, text: "", state: .open)))
        controller.onDelete("a")
        let list = NoteListViewController()
        list.onSelect(nil)
        list.onToggle(OpenTodo(path: "a", noteTitle: "a", todo: NoteTodo(offset: 0, text: "", state: .open)))
        list.onDelete("a")
        SidebarViewController().onSelect(.all)
    }
}

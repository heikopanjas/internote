import AppKit

/// The main window: sidebar, note list, and the note pane, with a search field and a New Note button in the toolbar.
///
/// Index changes arrive in bursts, one per note while the folder is scanned, so reloads are coalesced: the first change
/// schedules one reload after `reloadDelay`, and changes until then join it.
@MainActor
internal final class MainWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate, NSSearchFieldDelegate {
    internal static let initialSize = NSSize(width: 1_000, height: 640)
    internal static let minimumSize = NSSize(width: 720, height: 400)
    internal static let newNoteItem = NSToolbarItem.Identifier("newNote")
    internal static let searchItem = NSToolbarItem.Identifier("search")

    internal let window: NSWindow
    internal let sidebar = SidebarViewController()
    internal let list = NoteListViewController()
    internal let notePane = NotePlaceholderViewController()
    internal let search = NSSearchToolbarItem(itemIdentifier: MainWindowController.searchItem)
    /// Called when the user closes the window.
    internal var onClose: () -> Void = {}
    /// Called with the selected context, if any, to start a note there.
    internal var onNewNote: (String?) -> Void = { _ in }
    internal var onToggle: (OpenTodo) -> Void = { _ in }
    internal var onDelete: (String) -> Void = { _ in }
    /// The index the window shows; nil shows nothing.
    internal var store: NoteIndexStore? {
        didSet {
            self.scheduleReload()
        }
    }
    internal private(set) var reloadTask: Task<Void, Never>?
    private let reloadDelay: Duration

    internal init(reloadDelay: Duration = .milliseconds(100)) {
        self.reloadDelay = reloadDelay
        let split = NSSplitViewController()
        self.window = NSWindow(contentViewController: split)
        super.init()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: self.sidebar)
        sidebarItem.minimumThickness = 180
        let listItem = NSSplitViewItem(contentListWithViewController: self.list)
        listItem.minimumThickness = 260
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(listItem)
        split.addSplitViewItem(NSSplitViewItem(viewController: self.notePane))
        self.window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        self.window.isReleasedWhenClosed = false
        self.window.title = String(localized: "Internote")
        self.window.setContentSize(Self.initialSize)
        self.window.contentMinSize = Self.minimumSize
        self.window.delegate = self
        let toolbar = NSToolbar(identifier: "main")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        self.window.toolbar = toolbar
        self.window.toolbarStyle = .unified
        self.search.searchField.delegate = self
        self.sidebar.onSelect = { [weak self] _ in
            self?.scheduleReload()
        }
        self.list.onSelect = { [weak self] note in
            self?.notePane.show(note)
        }
        self.list.onToggle = { [weak self] todo in
            self?.onToggle(todo)
        }
        self.list.onDelete = { [weak self] path in
            self?.onDelete(path)
        }
        self.window.center()
    }

    internal func show() -> Void {
        self.window.makeKeyAndOrderFront(nil)
    }

    /// Puts the focus in the search field.
    internal func focusSearch() -> Void {
        self.show()
        self.search.beginSearchInteraction()
    }

    /// The text typed in the search field.
    internal var searchText: String {
        return self.search.searchField.stringValue
    }

    // MARK: - Loading

    /// Reloads soon, once for every change until then.
    internal func scheduleReload() -> Void {
        guard self.reloadTask == nil else {
            return
        }
        let delay = self.reloadDelay
        self.reloadTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            self?.reloadTask = nil
            await self?.reload()
        }
    }

    /// Reads the counts and the notes or open items the sidebar and search select. Open TODOs without search lists the items
    /// themselves; with search, the matching notes that have open items.
    internal func reload() async -> Void {
        guard let store = self.store else {
            self.sidebar.show(SidebarCounts())
            self.list.show(notes: [])
            return
        }
        self.sidebar.show((try? await store.counts()) ?? SidebarCounts())
        let filter = self.sidebar.selectedFilter
        let text = self.searchText
        if filter == .openTodos, SearchQuery.matchExpression(text) == nil {
            self.list.show(todos: (try? await store.openTodos()) ?? [])
        }
        else {
            self.list.show(notes: (try? await store.search(text, in: filter)) ?? [])
        }
    }

    // MARK: - Actions

    @objc internal func newNote(_ sender: Any?) -> Void {
        guard case .context(let context) = self.sidebar.selectedFilter else {
            self.onNewNote(nil)
            return
        }
        self.onNewNote(context)
    }

    internal func controlTextDidChange(_ notification: Notification) {
        self.scheduleReload()
    }

    internal func windowWillClose(_ notification: Notification) {
        self.onClose()
    }

    // MARK: - Toolbar

    internal func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace, Self.newNoteItem, Self.searchItem]
    }

    internal func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return self.toolbarDefaultItemIdentifiers(toolbar)
    }

    internal func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool
    )
        -> NSToolbarItem?
    {
        if itemIdentifier == Self.searchItem {
            return self.search
        }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = String(localized: "New Note")
        item.toolTip = String(localized: "New Note")
        item.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: item.label)
        item.target = self
        item.action = #selector(self.newNote(_:))
        return item
    }
}

import AppKit
import IntertextHost

/// The sidebar: a source list tree of the library entries, contexts, and tags with their counts, each holding its notes
/// behind a disclosure triangle.
///
/// A search field above the tree filters it: its owner narrows every entry to the notes the text matches.
/// Selecting a note opens it.
/// Reloads build new nodes, so open entries and the selection are kept by key.
@MainActor
internal final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuItemValidation {
    internal let outlineView = SidebarOutlineView()
    internal let searchField = NSSearchField()
    /// Says that the list couldn't be read, between the search field and the tree.
    internal let failureRow = NSStackView()
    internal let retryButton = NSButton(title: String(localized: "Try Again"), target: nil, action: nil)
    /// Called to read the list again.
    internal var onRetry: () -> Void = {}
    /// Whether the tree shows what was read before, since reading it again failed.
    internal var hasFailed = false {
        didSet {
            self.showFailure()
        }
    }
    /// Where the tree starts, with and without the row about a failure.
    private var treeTops: (failed: NSLayoutConstraint, usual: NSLayoutConstraint)?
    internal private(set) var nodes: [SidebarNode] = []
    /// The filter of the selected entry, or of the entry the selected note is under.
    internal private(set) var selectedFilter: NoteFilter = .all
    /// The note the selection opened, kept while it is listed somewhere.
    internal private(set) var selectedPath: String?
    /// The entries the user opened, by key.
    internal private(set) var expandedKeys: Set<String> = []
    /// Called with the note to open in the active tab.
    internal var onSelectNote: (String) -> Void = { _ in }
    /// Called with the note to open in a new tab: ⌘-click, or Open in New Tab from the context menu.
    internal var onOpenInNewTab: (String) -> Void = { _ in }
    /// Whether the current event is a click with ⌘ held.
    internal var isCommandClick: () -> Bool = {
        return SidebarViewController.isCommandClick(NSApp.currentEvent)
    }

    /// Whether the event is a click with ⌘ held: the mouse-down that selects the row, or the mouse-up that sends the
    /// outline view's action.
    internal static func isCommandClick(_ event: NSEvent?) -> Bool {
        let isClick = event?.type == .leftMouseDown || event?.type == .leftMouseUp
        return isClick && event?.modifierFlags.contains(.command) == true
    }
    /// Called with the note to delete and, when it is in the Trash already, the version of its file the row is about.
    internal var onDelete: (String, DiskVersion?) -> Void = { _, _ in }
    /// Called with the note to take out of the Trash.
    internal var onPutBack: (String) -> Void = { _ in }
    /// Called with a note and the sharing to give it, or nil to take its own away.
    internal var onSetSharing: (String, NoteSharing?) -> Void = { _, _ in }
    /// Whether notes with a sharing of their own have a lock.
    internal var showsSharing = false {
        didSet {
            if self.showsSharing != oldValue {
                self.outlineView.reloadData(forRowIndexes: IndexSet(integersIn: 0 ..< self.outlineView.numberOfRows), columnIndexes: [0])
            }
        }
    }
    /// The paper of the sidebar; white is the system's material.
    internal var tone = PaperTone.white {
        didSet {
            self.showTone()
        }
    }
    /// Covers the material with a paper tone.
    private let paper = NSBox()
    private var selectedKey = "entry:\(NoteFilter.all)"
    /// Set while the tree is replaced, so the selection it restores isn't reported, nor are the entries it opens.
    private var isReloading = false

    override internal func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry"))
        self.outlineView.addTableColumn(column)
        self.outlineView.outlineTableColumn = column
        self.outlineView.headerView = nil
        self.outlineView.style = .sourceList
        self.outlineView.floatsGroupRows = false
        self.outlineView.rowSizeStyle = .default
        self.outlineView.dataSource = self
        self.outlineView.delegate = self
        self.outlineView.target = self
        self.outlineView.action = #selector(self.clicked(_:))
        self.outlineView.doubleAction = #selector(self.doubleClicked(_:))
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: String(localized: "Open in New Tab"), action: #selector(self.openInNewTab(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: String(localized: "Put Back"), action: #selector(self.putBack(_:)), keyEquivalent: ""))
        for item in menu.items {
            item.target = self
        }
        let sharing = NSMenuItem(title: String(localized: "Sharing"), action: nil, keyEquivalent: "")
        let choices = NSMenu(title: sharing.title)
        for item in NoteSharing.menuItems(target: self, action: #selector(self.setSharing(_:))) {
            choices.addItem(item)
        }
        sharing.submenu = choices
        menu.insertItem(sharing, at: 1)
        self.outlineView.menu = menu
        let scrollView = NSScrollView()
        scrollView.documentView = self.outlineView
        scrollView.drawsBackground = false
        self.searchField.placeholderString = String(localized: "Search")
        self.searchField.sendsWholeSearchString = false
        self.searchField.controlSize = .regular
        // The sidebar material behind the search field too, not only behind the source list.
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        self.paper.boxType = .custom
        self.paper.borderWidth = 0
        self.paper.autoresizingMask = [.width, .height]
        self.paper.frame = view.bounds
        view.addSubview(self.paper)
        self.showTone()
        self.configureFailureRow()
        for subview in [self.searchField, self.failureRow, scrollView] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            self.searchField.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            self.searchField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            self.searchField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            self.failureRow.topAnchor.constraint(equalTo: self.searchField.bottomAnchor, constant: 8),
            self.failureRow.leadingAnchor.constraint(equalTo: self.searchField.leadingAnchor),
            self.failureRow.trailingAnchor.constraint(equalTo: self.searchField.trailingAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        self.treeTops = (
            scrollView.topAnchor.constraint(equalTo: self.failureRow.bottomAnchor, constant: 6), scrollView.topAnchor.constraint(equalTo: self.searchField.bottomAnchor, constant: 6)
        )
        self.view = view
        self.showFailure()
    }

    private func configureFailureRow() -> Void {
        let label = NSTextField(wrappingLabelWithString: String(localized: "Internote couldn't read its index. This list may be incomplete or out of date."))
        label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .systemOrange
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.retryButton.controlSize = .small
        self.retryButton.font = label.font
        self.retryButton.target = self
        self.retryButton.action = #selector(self.retry(_:))
        self.failureRow.orientation = .vertical
        self.failureRow.alignment = .leading
        self.failureRow.spacing = 6
        self.failureRow.setViews([label, self.retryButton], in: .leading)
    }

    private func showFailure() -> Void {
        self.failureRow.isHidden = self.hasFailed == false
        // Never both at once, not even for a moment.
        self.treeTops?.failed.isActive = false
        self.treeTops?.usual.isActive = self.hasFailed == false
        self.treeTops?.failed.isActive = self.hasFailed
    }

    @objc private func retry(_ sender: Any?) -> Void {
        self.onRetry()
    }

    private func showTone() -> Void {
        self.paper.isHidden = self.tone.sidebar == nil
        self.paper.fillColor = self.tone.sidebar ?? .clear
    }

    /// Shows new content, keeping open entries and the selection; a selected entry that is gone gives way to All Notes.
    internal func show(_ content: SidebarContent) -> Void {
        _ = self.view
        self.isReloading = true
        self.nodes = SidebarNode.tree(content)
        self.outlineView.reloadData()
        let all = self.nodes.flatMap(\.subtree)
        for node in all {
            switch node.kind {
                case .section:
                    self.outlineView.expandItem(node)
                case .entry where content.isSearching == true && node.children.isEmpty == false:
                    self.outlineView.expandItem(node)
                default:
                    if self.expandedKeys.contains(node.key) == true {
                        self.outlineView.expandItem(node)
                    }
            }
        }
        let byPath = all.first { $0.notePath != nil && $0.notePath == self.selectedPath }
        let found = all.first { $0.key == self.selectedKey } ?? byPath
        if let found = found {
            self.select(found, remembering: true)
        }
        else {
            // A search that hides the selection selects its entry for now and finds the selection again afterwards.
            let entry = all.first { $0.key == "entry:\(self.selectedFilter)" } ?? all.first { $0.filter == .all }
            self.select(entry, remembering: content.isSearching == false)
        }
        self.isReloading = false
    }

    /// Selects the note a tab shows, where it is listed in an open entry, without opening it again; the entry of the
    /// current selection comes first.
    internal func reveal(_ path: String?) -> Void {
        _ = self.view
        self.selectedPath = path
        let rows = self.nodes.flatMap(\.subtree).filter { $0.notePath != nil && $0.notePath == path && self.outlineView.row(forItem: $0) >= 0 }
        guard let node = rows.first(where: { $0.filter == self.selectedFilter }) ?? rows.first else {
            return
        }
        self.isReloading = true
        self.select(node, remembering: true)
        self.isReloading = false
    }

    /// The node a context menu or click is about: the clicked row, else the selected one.
    private var targetNode: SidebarNode? {
        let row = self.outlineView.clickedRow >= 0 ? self.outlineView.clickedRow : self.outlineView.selectedRow
        return self.outlineView.item(atRow: row) as? SidebarNode
    }

    /// A ⌘-click opens the clicked note in a new tab.
    @objc internal func clicked(_ sender: Any?) -> Void {
        if self.isCommandClick() == true {
            self.openInNewTab(sender)
        }
    }

    /// A double-click opens a note in a new tab, and opens or closes an entry.
    @objc internal func doubleClicked(_ sender: Any?) -> Void {
        guard let node = self.targetNode else {
            return
        }
        if let path = node.notePath {
            self.onOpenInNewTab(path)
        }
        else if self.outlineView.isItemExpanded(node) == true {
            self.outlineView.collapseItem(node)
        }
        else {
            self.outlineView.expandItem(node)
        }
    }

    @objc internal func openInNewTab(_ sender: Any?) -> Void {
        if let path = self.targetNode?.notePath {
            self.onOpenInNewTab(path)
        }
    }

    /// Selects the node, opening the entries above it.
    private func select(_ node: SidebarNode?, remembering: Bool) -> Void {
        var ancestors: [SidebarNode] = []
        var parent = node?.parent
        while let current = parent {
            ancestors.insert(current, at: 0)
            parent = current.parent
        }
        for ancestor in ancestors {
            self.outlineView.expandItem(ancestor)
        }
        let row = self.outlineView.row(forItem: node)
        self.outlineView.selectRowIndexes(row >= 0 ? IndexSet(integer: row) : IndexSet(), byExtendingSelection: false)
        if remembering == true {
            self.remember(node)
        }
    }

    private func remember(_ node: SidebarNode?) -> Void {
        if let node = node, let filter = node.filter {
            self.selectedKey = node.key
            self.selectedFilter = filter
        }
    }

    /// The selected row's node.
    internal var selectedNode: SidebarNode? {
        return self.outlineView.item(atRow: self.outlineView.selectedRow) as? SidebarNode
    }

    /// Deletes the selected note, through Edit › Delete or the Delete keys.
    @objc internal func delete(_ sender: Any?) -> Void {
        if case .note(let path, _, _, let version, let filter)? = self.selectedNode?.kind {
            self.onDelete(path, filter == .trash ? version : nil)
        }
    }

    @objc internal func putBack(_ sender: Any?) -> Void {
        if let node = self.targetNode, let path = node.notePath, node.filter == .trash {
            self.onPutBack(path)
        }
    }

    @objc internal func setSharing(_ sender: NSMenuItem) -> Void {
        if let path = self.targetNode?.notePath {
            self.onSetSharing(path, sender.sharing)
        }
    }

    /// Lets go of the selected note, which was deleted: its entry is selected from the next reload on, instead of the note
    /// wherever it is listed now.
    internal func releaseSelectedNote() -> Void {
        self.selectedPath = nil
        self.selectedKey = "entry:\(self.selectedFilter)"
    }

    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(self.openInNewTab(_:)) {
            return self.targetNode?.notePath != nil
        }
        if menuItem.action == #selector(self.putBack(_:)) {
            return self.targetNode?.notePath != nil && self.targetNode?.filter == .trash
        }
        if menuItem.action == #selector(self.setSharing(_:)) {
            guard case .note(_, _, let sharing, _, _)? = self.targetNode?.kind else {
                menuItem.state = .off
                return false
            }
            menuItem.state = menuItem.sharing == sharing ? .on : .off
            return true
        }
        guard menuItem.action == #selector(NSText.delete(_:)) else {
            return true
        }
        if case .note? = self.selectedNode?.kind {
            return true
        }
        return false
    }

    // MARK: - Data source

    internal func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        return (item as? SidebarNode)?.children.count ?? self.nodes.count
    }

    internal func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        return (item as? SidebarNode)?.children[index] ?? self.nodes[index]
    }

    internal func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        return (item as? SidebarNode)?.children.isEmpty == false
    }

    // MARK: - Delegate

    internal func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        return (item as? SidebarNode)?.filter == nil
    }

    internal func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        return (item as? SidebarNode)?.filter != nil
    }

    internal func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        return (item as? SidebarNode).map { self.view(for: $0) }
    }

    /// The font of every row's title, from the sidebar size in System Settings, as Mail and Finder use it. The outline view
    /// adjusts some cells' fonts itself, but not reliably every cell's, so the rows set it.
    internal var rowFont: NSFont {
        switch self.outlineView.effectiveRowSizeStyle {
            case .small:
                return NSFont.systemFont(ofSize: 11)
            case .large:
                return NSFont.systemFont(ofSize: 15)
            default:
                return NSFont.systemFont(ofSize: 13)
        }
    }

    private func view(for node: SidebarNode) -> NSView {
        let view: NSTableCellView
        switch node.kind {
            case .section(let title):
                return SidebarSectionView(title: title)
            case .entry(_, let title, let symbol, let count):
                view = SidebarEntryView(title: title, symbol: symbol, count: count)
            case .note(_, let title, let sharing, _, _):
                view = SidebarEntryView(title: title, symbol: "doc.text", count: nil, sharing: self.showsSharing == true ? sharing : nil)
        }
        view.textField?.font = self.rowFont
        return view
    }

    /// Remembers an entry the user opened.
    internal func outlineViewItemDidExpand(_ notification: Notification) {
        let node = notification.userInfo?["NSObject"] as? SidebarNode
        if self.isReloading == false, let key = node?.key {
            self.expandedKeys.insert(key)
        }
    }

    internal func outlineViewItemDidCollapse(_ notification: Notification) {
        if let node = notification.userInfo?["NSObject"] as? SidebarNode {
            self.expandedKeys.remove(node.key)
        }
    }

    internal func outlineViewSelectionDidChange(_ notification: Notification) {
        guard self.isReloading == false, let node = self.selectedNode else {
            return
        }
        self.remember(node)
        // A ⌘-click opens a new tab through the click action instead.
        if let path = node.notePath, self.isCommandClick() == false {
            self.selectedPath = path
            self.onSelectNote(path)
        }
    }
}

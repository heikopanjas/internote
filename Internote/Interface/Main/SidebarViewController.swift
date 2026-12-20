import AppKit

/// The sidebar: a source list of the library entries, contexts, and tags, each with its count.
@MainActor
internal final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    internal let outlineView = NSOutlineView()
    internal private(set) var nodes: [SidebarNode] = []
    /// The filter of the selected entry.
    internal private(set) var selectedFilter: NoteFilter = .all
    internal var onSelect: (NoteFilter) -> Void = { _ in }

    override internal func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry"))
        self.outlineView.addTableColumn(column)
        self.outlineView.outlineTableColumn = column
        self.outlineView.headerView = nil
        self.outlineView.style = .sourceList
        self.outlineView.floatsGroupRows = false
        self.outlineView.dataSource = self
        self.outlineView.delegate = self
        let scrollView = NSScrollView()
        scrollView.documentView = self.outlineView
        scrollView.drawsBackground = false
        self.view = scrollView
    }

    /// Shows new counts, keeping the selected entry when it still exists and selecting All Notes otherwise.
    internal func show(_ counts: SidebarCounts) -> Void {
        _ = self.view
        self.nodes = SidebarNode.tree(counts)
        self.outlineView.reloadData()
        self.outlineView.expandItem(nil, expandChildren: true)
        let entries = self.nodes.flatMap(\.children)
        let index = entries.firstIndex { $0.filter == self.selectedFilter }
        if index == nil {
            // The selected context or tag is gone; All Notes, the first entry, takes over.
            self.selectedFilter = .all
        }
        let row = self.outlineView.row(forItem: entries[index ?? 0])
        self.outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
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
        return (item as? SidebarNode).map(Self.view(for:))
    }

    private static func view(for node: SidebarNode) -> NSView {
        switch node.kind {
            case .section(let title):
                let label = NSTextField(labelWithString: title)
                label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
                label.textColor = .secondaryLabelColor
                return label
            case .entry(_, let title, let symbol, let count):
                return SidebarEntryView(title: title, symbol: symbol, count: count)
        }
    }

    internal func outlineViewSelectionDidChange(_ notification: Notification) {
        guard let filter = (self.outlineView.item(atRow: self.outlineView.selectedRow) as? SidebarNode)?.filter, filter != self.selectedFilter else {
            return
        }
        self.selectedFilter = filter
        self.onSelect(filter)
    }
}

import AppKit

/// The list of notes the sidebar and search select, newest first, or in Open TODOs the open items with working checkboxes.
@MainActor
internal final class NoteListViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSMenuItemValidation {
    internal static let rowHeight: CGFloat = 64

    internal let tableView = NoteTableView()
    internal private(set) var rows: [NoteListRow] = []
    /// The time relative dates count from.
    internal var now: () -> Date = Date.init
    internal var onSelect: (NoteSummary?) -> Void = { _ in }
    internal var onToggle: (OpenTodo) -> Void = { _ in }
    internal var onDelete: (String) -> Void = { _ in }

    override internal func loadView() {
        self.tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note")))
        self.tableView.headerView = nil
        self.tableView.style = .inset
        self.tableView.dataSource = self
        self.tableView.delegate = self
        let scrollView = NSScrollView()
        scrollView.documentView = self.tableView
        scrollView.hasVerticalScroller = true
        self.view = scrollView
    }

    internal func show(notes: [NoteSummary]) -> Void {
        self.show(notes.map(NoteListRow.note))
    }

    internal func show(todos: [OpenTodo]) -> Void {
        self.show(NoteListRow.rows(for: todos))
    }

    /// Shows new rows, keeping the selected note selected when it is still listed.
    private func show(_ rows: [NoteListRow]) -> Void {
        _ = self.view
        let selected = self.selectedNote?.path
        self.rows = rows
        self.tableView.reloadData()
        if let index = rows.firstIndex(where: { $0.path == selected && $0.isNote == true }) {
            self.tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        }
        else {
            self.onSelect(nil)
        }
    }

    /// The selected row's note, when it is a note row.
    internal var selectedNote: NoteSummary? {
        guard self.rows.indices.contains(self.tableView.selectedRow), case .note(let note) = self.rows[self.tableView.selectedRow] else {
            return nil
        }
        return note
    }

    /// Moves the selected note to the Trash, through Edit › Delete or the Delete keys.
    @objc internal func delete(_ sender: Any?) -> Void {
        if let note = self.selectedNote {
            self.onDelete(note.path)
        }
    }

    internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        return menuItem.action != #selector(NSText.delete(_:)) || self.selectedNote != nil
    }

    @objc internal func toggle(_ sender: NSButton) -> Void {
        if case .todo(let todo) = self.rows[sender.tag] {
            self.onToggle(todo)
        }
    }

    // MARK: - Table

    internal func numberOfRows(in tableView: NSTableView) -> Int {
        return self.rows.count
    }

    internal func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .group = self.rows[row] {
            return true
        }
        return false
    }

    internal func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        return self.rows[row].isNote == true ? Self.rowHeight : 28
    }

    internal func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        return self.rows[row].isNote
    }

    internal func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch self.rows[row] {
            case .note(let note):
                return NoteCellView(note: note, now: self.now())
            case .group(_, let title):
                let label = NSTextField(labelWithString: title)
                label.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
                return label
            case .todo(let todo):
                let checkbox = NSButton(checkboxWithTitle: todo.todo.text, target: self, action: #selector(self.toggle(_:)))
                checkbox.allowsMixedState = true
                checkbox.state = todo.todo.state == .partial ? .mixed : .off
                checkbox.tag = row
                return checkbox
        }
    }

    internal func tableViewSelectionDidChange(_ notification: Notification) {
        self.onSelect(self.selectedNote)
    }
}

extension NoteListRow {
    fileprivate var isNote: Bool {
        if case .note = self {
            return true
        }
        return false
    }
}

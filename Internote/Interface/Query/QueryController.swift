import AppKit

/// The popup for structured queries: the notes the typed query finds, from the first letter on, without leaving the field.
///
/// The arrows select a note, Return opens it, and ⌘Return opens it in a new tab. `@` and `#` offer the names the notes have. A query that
/// is only unfinished finds the notes of its finished part and gets no complaint, unless Return has nothing to open.
@MainActor
internal final class QueryController: NSObject, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, WindowPopup {
    internal static let maximumRows = 8
    internal static let statusHeight: CGFloat = 30
    internal static let listPadding: CGFloat = 6

    internal let panel: PopupPanel
    internal let tableView = NSTableView()
    /// The number of notes found, what is wrong with the query, or without one an example.
    internal let statusLabel = NSTextField(labelWithString: "")
    internal let keysLabel = NSTextField(labelWithString: String(localized: "↩ Open   ⌘↩ Open in New Tab"))
    internal let mentionPicker: MentionPicker
    /// Called with the path of the note to open, and whether in a new tab.
    internal var onOpen: (String, Bool) -> Void = { _, _ in }
    /// Called when the popup opened or closed.
    internal var onVisibilityChange: (Bool) -> Void = { _ in }
    /// Reads a text to VoiceOver users: the focus stays in the field, so the list's selection isn't read by itself.
    internal var announce: @MainActor (String) -> Void = NSAccessibility.announce
    /// Whether the current event is a click with ⌘ held.
    internal var isCommandClick: () -> Bool = {
        return SidebarViewController.isCommandClick(NSApp.currentEvent)
    }
    /// The row of the click the list is handling; a seam, since tests can't click.
    internal var clickedRow: (NSTableView) -> Int = { tableView in
        return tableView.clickedRow
    }
    /// The index to search. Notes of the one before are gone at once, so none can be opened.
    internal var store: NoteIndexStore? {
        didSet {
            if self.store !== oldValue {
                self.show([], selecting: nil)
                self.reload()
            }
        }
    }
    internal private(set) var notes: [NoteSummary] = [] {
        didSet {
            self.tableView.reloadData()
        }
    }
    internal private(set) var loadTask: Task<Void, Never>?
    internal private(set) var openTask: Task<Void, Never>?
    private var loadCount = 0
    private var hasQuery = false
    private var error: QueryError?
    /// Whether an unfinished query is reported too, since Return was pressed.
    private var isReportingUnfinished = false
    private let list = NSScrollView()

    override internal init() {
        self.panel = PopupPanel(
            title: String(localized: "Structured Query"), symbol: "rectangle.stack", contentHeight: Self.statusHeight)
        self.mentionPicker = MentionPicker(textView: self.panel.editor, use: .completing)
        super.init()
        self.panel.field.delegate = self
        self.panel.onClose = { [weak self] in
            self?.close()
        }
        self.panel.onCommandReturn = { [weak self] in
            self?.openSelected(inNewTab: true)
        }
        self.tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note")))
        self.tableView.headerView = nil
        self.tableView.style = .plain
        self.tableView.backgroundColor = .clear
        self.tableView.rowHeight = QueryResultView.height
        self.tableView.intercellSpacing = .zero
        self.tableView.refusesFirstResponder = true
        self.tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.target = self
        self.tableView.action = #selector(self.clicked(_:))
        self.tableView.setAccessibilityLabel(String(localized: "Notes"))
        self.layOut()
        // A text field has no delegate method for its selection.
        NotificationCenter.default.addObserver(self, selector: #selector(self.selectionDidChange(_:)), name: NSTextView.didChangeSelectionNotification, object: self.panel.editor)
        self.updateStatus()
    }

    private func layOut() -> Void {
        self.list.documentView = self.tableView
        self.list.drawsBackground = false
        self.list.hasVerticalScroller = true
        self.list.autohidesScrollers = true
        self.statusLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        self.statusLabel.lineBreakMode = .byTruncatingTail
        self.statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.keysLabel.font = self.statusLabel.font
        self.keysLabel.textColor = .tertiaryLabelColor
        let separator = NSBox()
        separator.boxType = .separator
        let content = self.panel.content
        for view in [separator, self.list, self.statusLabel, self.keysLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        // Without notes there is no room for the list, not even for its padding.
        let listBottom = self.list.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Self.statusHeight)
        listBottom.priority = PopupPanel.flexiblePriority
        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: content.topAnchor),
            separator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            self.list.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.listPadding),
            self.list.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.listPadding),
            self.list.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.listPadding),
            listBottom,
            self.statusLabel.centerYAnchor.constraint(equalTo: content.bottomAnchor, constant: -Self.statusHeight / 2),
            self.statusLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            self.statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: self.keysLabel.leadingAnchor, constant: -12),
            self.keysLabel.centerYAnchor.constraint(equalTo: self.statusLabel.centerYAnchor),
            self.keysLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16)
        ])
    }

    /// The height below the field for this many notes.
    private static func contentHeight(rows: Int) -> CGFloat {
        return rows == 0 ? Self.statusHeight : CGFloat(min(rows, Self.maximumRows)) * QueryResultView.height + Self.listPadding + Self.statusHeight
    }

    // MARK: - Opening and closing

    internal var isShown: Bool {
        return self.panel.isShown
    }

    /// Opens the popup under a view of the window with the last query, whose notes may have changed meanwhile.
    internal func show(over window: NSWindow, under anchor: NSView) -> Void {
        self.panel.show(over: window, under: anchor)
        self.reload()
        self.onVisibilityChange(true)
    }

    internal func close() -> Void {
        guard self.isShown == true else {
            return
        }
        self.mentionPicker.close()
        self.panel.dismiss()
        self.onVisibilityChange(false)
    }

    // MARK: - Searching

    internal func controlTextDidChange(_ notification: Notification) {
        self.isReportingUnfinished = false
        self.mentionPicker.textDidChange()
        self.search(selecting: nil)
    }

    @objc private func selectionDidChange(_ notification: Notification) {
        self.mentionPicker.follow()
    }

    /// Searches again after the notes changed, and keeps the selected note.
    internal func reload() -> Void {
        self.search(selecting: self.selectedNote?.path)
    }

    /// Searches for what is typed and selects the note, or else the best one. Only the latest search shows its notes.
    private func search(selecting path: String?) -> Void {
        let text = self.panel.field.stringValue
        self.error = Query.error(in: text)
        let query = try? Query.whileTyping(text)
        self.loadCount += 1
        let number = self.loadCount
        self.hasQuery = query != nil
        guard let query = query, let store = self.store else {
            self.show([], selecting: nil)
            return
        }
        self.loadTask = Task {
            let notes = (try? await store.notes(matching: query)) ?? []
            if number == self.loadCount {
                self.show(notes, selecting: path)
            }
        }
    }

    private func show(_ notes: [NoteSummary], selecting path: String?) -> Void {
        self.notes = notes
        self.panel.contentHeight = Self.contentHeight(rows: notes.count)
        self.panel.contentView?.layoutSubtreeIfNeeded()
        self.tableView.sizeLastColumnToFit()
        if notes.isEmpty == false {
            self.select(notes.firstIndex { $0.path == path } ?? 0)
        }
        self.updateStatus()
    }

    // MARK: - Status

    private var statusText: String {
        if let error = self.reportedError {
            return error.message
        }
        switch self.notes.count {
            case 0:
                return self.hasQuery == true ? String(localized: "No notes") : String(localized: "Example: @Home and (#shopping or milk) not \"oat milk\"")
            case 1:
                return String(localized: "1 note")
            case NoteIndexStore.searchLimit:
                return String(localized: "The first \(self.notes.count) notes")
            default:
                return String(localized: "\(self.notes.count) notes")
        }
    }

    private var reportedError: QueryError? {
        return self.error.flatMap { $0.isUnfinished == false || self.isReportingUnfinished == true ? $0 : nil }
    }

    private func updateStatus() -> Void {
        let text = self.statusText
        let isError = self.reportedError != nil
        self.keysLabel.isHidden = self.notes.isEmpty
        self.statusLabel.textColor = isError == true ? .systemRed : .secondaryLabelColor
        self.markError()
        if self.statusLabel.stringValue != text {
            self.statusLabel.stringValue = text
            if self.isShown == true {
                self.announce(text)
            }
        }
    }

    /// Shows in red which part of the query is wrong. A composition, such as a dead key's, has a look of its own.
    private func markError() -> Void {
        guard self.panel.editor.hasMarkedText() == false, let storage = self.panel.editor.textStorage else {
            return
        }
        let whole = NSRange(location: 0, length: storage.length)
        storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: whole)
        if let range = self.reportedError?.range.intersection(whole) {
            storage.addAttribute(.foregroundColor, value: NSColor.systemRed, range: range)
        }
    }

    // MARK: - Choosing

    private var selectedNote: NoteSummary? {
        let row = self.tableView.selectedRow
        return self.notes.indices.contains(row) == true ? self.notes[row] : nil
    }

    private func select(_ row: Int) -> Void {
        self.tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        self.tableView.scrollRowToVisible(row)
    }

    private func moveSelection(by offset: Int) -> Void {
        guard self.notes.isEmpty == false else {
            return
        }
        let row = min(max(self.tableView.selectedRow + offset, 0), self.notes.count - 1)
        self.select(row)
        self.announce(QueryResultView.spoken(self.notes[row]))
    }

    internal func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard self.mentionPicker.handle(commandSelector) == false else {
            return true
        }
        switch commandSelector {
            case #selector(NSResponder.moveDown(_:)):
                self.moveSelection(by: 1)
            case #selector(NSResponder.moveUp(_:)):
                self.moveSelection(by: -1)
            case #selector(NSResponder.insertNewline(_:)):
                self.openSelected(inNewTab: false)
            case #selector(NSResponder.cancelOperation(_:)):
                self.close()
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
                // There is nowhere else to go.
                break
            default:
                return false
        }
        return true
    }

    /// Opens the selected note once the search for what is typed is done, or says what is missing when there is none.
    private func openSelected(inNewTab: Bool) -> Void {
        self.openTask = Task {
            await self.loadTask?.value
            if let note = self.selectedNote {
                self.open(note, inNewTab: inNewTab)
            }
            else {
                self.isReportingUnfinished = true
                self.updateStatus()
            }
        }
    }

    private func open(_ note: NoteSummary, inNewTab: Bool) -> Void {
        // The popup may have closed during the search.
        if self.isShown == true {
            self.close()
            self.onOpen(note.path, inNewTab)
        }
    }

    @objc internal func clicked(_ sender: Any?) -> Void {
        let row = self.clickedRow(self.tableView)
        if self.notes.indices.contains(row) == true {
            self.open(self.notes[row], inNewTab: self.isCommandClick())
        }
    }

    // MARK: - Table

    internal func numberOfRows(in tableView: NSTableView) -> Int {
        return self.notes.count
    }

    internal func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return MentionRowView()
    }

    internal func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        return QueryResultView(note: self.notes[row])
    }
}

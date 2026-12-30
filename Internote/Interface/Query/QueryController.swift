import AppKit

/// The popup for structured queries: the notes the typed query finds, from the first letter on, without leaving the field.
///
/// The arrows select a note, Return opens it, and ⌘Return opens it in a new tab. `@` and `#` offer the names the notes have. A query that
/// is only unfinished finds the notes of its finished part and gets no complaint, unless Return has nothing to open.
@MainActor
internal final class QueryController: NSObject, NSTextFieldDelegate, ButtonPopup {
    internal static let maximumRows = PopupListView.maximumRows
    internal static let statusHeight = PopupListView.statusHeight
    internal static let listPadding = PopupListView.padding

    internal let panel: FieldPopupPanel
    internal let list = PopupListView(label: String(localized: "Notes"))
    internal let mentionPicker: MentionPicker
    /// Called with the path of the note to open, and whether in a new tab.
    internal var onOpen: (String, Bool) -> Void = { _, _ in }
    /// Called when the popup opened or closed.
    internal var onVisibilityChange: (Bool) -> Void = { _ in }
    /// Whether the current event is a click with ⌘ held.
    internal var isCommandClick: () -> Bool = {
        return SidebarViewController.isCommandClick(NSApp.currentEvent)
    }
    /// The index to search. Notes of the one before are gone at once, so none can be opened.
    internal var store: NoteIndexStore? {
        didSet {
            if self.store !== oldValue {
                self.hasFailed = false
                self.show([], selecting: nil)
                self.reload()
            }
        }
    }
    internal private(set) var notes: [NoteSummary] = []
    internal private(set) var loadTask: Task<Void, Never>?
    internal private(set) var openTask: Task<Void, Never>?
    private var loadCount = 0
    private var hasQuery = false
    /// Whether the last search couldn't read the index.
    private var hasFailed = false
    /// The query whose notes show.
    private var shownQuery: Query?
    private var error: QueryError?
    /// Whether an unfinished query is reported too, since Return was pressed.
    private var isReportingUnfinished = false

    override internal init() {
        self.panel = FieldPopupPanel(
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
        self.list.keysLabel.stringValue = String(localized: "↩ Open   ⌘↩ Open in New Tab")
        self.list.onClick = { [weak self] row in
            self?.clicked(row)
        }
        self.list.fill(self.panel.content)
        // A text field has no delegate method for its selection.
        NotificationCenter.default.addObserver(self, selector: #selector(self.selectionDidChange(_:)), name: NSTextView.didChangeSelectionNotification, object: self.panel.editor)
        self.updateStatus()
    }

    // MARK: - Opening and closing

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
        self.loadTask?.cancel()
        guard let query = query, let store = self.store else {
            self.hasFailed = false
            self.show([], selecting: nil)
            return
        }
        self.loadTask = Task {
            let result: Result<[NoteSummary], any Error>
            do {
                result = .success(try await store.notes(matching: query))
            }
            catch {
                result = .failure(error)
            }
            guard number == self.loadCount else {
                return
            }
            // The notes of the same query are still the best there is; those of another one, or of an index that is closed, would be wrong.
            var notes = self.shownQuery == query ? self.notes : []
            self.hasFailed = false
            switch result {
                case .success(let found):
                    notes = found
                case .failure(let error):
                    self.hasFailed = true
                    if error as? SQLiteError == .closed {
                        notes = []
                    }
            }
            self.shownQuery = query
            self.show(notes, selecting: path)
        }
    }

    private func show(_ notes: [NoteSummary], selecting path: String?) -> Void {
        self.notes = notes
        self.list.show(notes.map(PopupListView.Row.init(note:)), selecting: notes.firstIndex { $0.path == path } ?? 0, in: self.panel)
        self.updateStatus()
    }

    // MARK: - Status

    private var statusText: String {
        if let error = self.reportedError {
            return error.message
        }
        guard self.hasFailed == false else {
            return self.notes.isEmpty == true
                ? String(localized: "The search didn't work. Press Return to try again.") : String(localized: "The search didn't work. These notes may be out of date.")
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
        self.list.keysLabel.isHidden = self.notes.isEmpty
        self.markError()
        self.list.say(self.statusText, isError: self.reportedError != nil || self.hasFailed == true, isShown: self.isShown)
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
        return self.list.selectedRow.map { self.notes[$0] }
    }

    internal func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard self.mentionPicker.handle(commandSelector) == false else {
            return true
        }
        switch commandSelector {
            case #selector(NSResponder.moveDown(_:)):
                self.list.moveSelection(by: 1)
            case #selector(NSResponder.moveUp(_:)):
                self.list.moveSelection(by: -1)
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
            else if self.hasFailed == true {
                self.reload()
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

    private func clicked(_ row: Int) -> Void {
        self.open(self.notes[row], inNewTab: self.isCommandClick())
    }
}

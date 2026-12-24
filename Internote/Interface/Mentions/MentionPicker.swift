import AppKit

/// Offers contexts and tags while they are typed into a text view: `@` or `#` opens a list under the caret, further typing
/// narrows it, and Return, Tab, or a click put the chosen name into the text.
///
/// The text view's delegate forwards its changes and commands. The list never takes the focus, so typing goes on in the text;
/// what is typed counts as a mention whether it was chosen or not. It opens only when the sign itself is typed, so moving the
/// caret into a mention shows nothing.
@MainActor
internal final class MentionPicker: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    internal enum Row: Equatable {
        case existing(String)
        case create(String)
        /// Nothing to choose yet; says what to do.
        case hint

        /// The name to put into the text; nil for the hint.
        internal var name: String? {
            switch self {
                case .existing(let name), .create(let name):
                    return name
                case .hint:
                    return nil
            }
        }
    }

    /// The names in the notes, read each time the list opens.
    internal var suggestions: () async -> MentionSuggestions = { MentionSuggestions() }
    /// Whether the text takes mentions now, unlike a note's source.
    internal var isEnabled: () -> Bool = { true }
    internal let panel = MentionPickerPanel()
    /// The mention being typed while the picker follows it.
    internal private(set) var mention: Mention.Unfinished?
    /// The table is told about every change, also when the list closes: AppKit may still lay out a closed list and would ask for
    /// rows that are gone.
    internal private(set) var rows: [Row] = [] {
        didSet {
            self.panel.tableView.reloadData()
        }
    }
    internal private(set) var loadTask: Task<Void, Never>?

    private weak var textView: NSTextView?
    /// What the list offers; stays after it closed.
    private var kind = Mention.Kind.context
    /// The names to choose from; nil until they are read.
    private var names: [String]?

    internal init(textView: NSTextView) {
        self.textView = textView
        super.init()
        self.panel.tableView.dataSource = self
        self.panel.tableView.delegate = self
        self.panel.tableView.target = self
        self.panel.tableView.action = #selector(self.clicked(_:))
    }

    // MARK: - Following the text

    /// After the text changed: a sign typed just now opens the list, and an open one follows what is typed.
    internal func textDidChange() -> Void {
        guard let textView = self.textView, self.isEnabled() == true, textView.hasMarkedText() == false else {
            return
        }
        if self.mention == nil, let mention = self.unfinished(), mention.name.isEmpty == true, textView.window?.firstResponder === textView {
            self.open(mention, in: textView)
        }
        else {
            self.follow()
        }
    }

    /// Keeps an open list with the mention at the caret, and closes it when the caret left it. A composition, such as a dead
    /// key's, is waited for.
    internal func follow() -> Void {
        guard let mention = self.mention, self.textView?.hasMarkedText() == false else {
            return
        }
        guard let current = self.unfinished(), current.range.location == mention.range.location, current.kind == mention.kind else {
            self.close()
            return
        }
        self.mention = current
        self.update()
    }

    private func unfinished() -> Mention.Unfinished? {
        guard let textView = self.textView, textView.selectedRange().length == 0, let text = textView.textStorage?.mutableString else {
            return nil
        }
        return Mention.unfinished(in: text, caret: textView.selectedRange().location)
    }

    private func open(_ mention: Mention.Unfinished, in textView: NSTextView) -> Void {
        self.mention = mention
        self.kind = mention.kind
        self.names = nil
        // Names only this text has, such as in a draft, aren't in the index yet.
        let own = Mention.all(in: textView.string).filter { $0.kind == mention.kind }.map(\.name)
        NotificationCenter.default.addObserver(self, selector: #selector(self.windowDidResignKey(_:)), name: NSWindow.didResignKeyNotification, object: textView.window)
        if let clipView = textView.enclosingScrollView?.contentView {
            clipView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(self.didScroll(_:)), name: NSView.boundsDidChangeNotification, object: clipView)
        }
        self.loadTask = Task {
            let names = await self.suggestions().names(mention.kind).filter(Mention.isName)
            if self.mention?.range.location == mention.range.location {
                self.names = Mention.unique(names + own).sorted { Mention.key($0) < Mention.key($1) }
                self.update()
            }
        }
    }

    internal func close() -> Void {
        guard self.mention != nil else {
            return
        }
        self.mention = nil
        self.rows = []
        NotificationCenter.default.removeObserver(self)
        self.panel.dismiss()
    }

    @objc private func windowDidResignKey(_ notification: Notification) {
        self.close()
    }

    @objc private func didScroll(_ notification: Notification) {
        self.place()
    }

    // MARK: - The list

    /// The rows for what is typed: names starting with it, then names containing it, ignoring case and accents, and at last a
    /// new name when none is the same.
    internal static func rows(for typed: String, in names: [String]) -> [Row] {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let starting = names.filter { typed.isEmpty == true || $0.range(of: typed, options: options.union(.anchored)) != nil }
        let containing = names.filter { starting.contains($0) == false && $0.range(of: typed, options: options) != nil }
        let rows = (starting + containing).map(Row.existing)
        if typed.isEmpty == true, rows.isEmpty == true {
            return [.hint]
        }
        let isNew = Mention.isName(typed) == true && names.contains { Mention.key($0) == Mention.key(typed) } == false
        return isNew == true ? rows + [.create(typed)] : rows
    }

    private func update() -> Void {
        guard let mention = self.mention, let names = self.names else {
            return
        }
        self.rows = Self.rows(for: mention.name, in: names)
        self.panel.tableView.selectRowIndexes(self.rows.first?.name == nil ? IndexSet() : IndexSet(integer: 0), byExtendingSelection: false)
        self.place()
    }

    /// Puts the list under the mention's sign, or closes it when the sign scrolled out of view.
    private func place() -> Void {
        guard let textView = self.textView, let window = textView.window, let mention = self.mention, self.rows.isEmpty == false else {
            self.panel.dismiss()
            return
        }
        let anchor = textView.firstRect(forCharacterRange: NSRange(location: mention.range.location, length: 1), actualRange: nil)
        let visible = window.convertToScreen(textView.convert(textView.visibleRect, to: nil))
        guard anchor.intersects(visible) == true else {
            self.close()
            return
        }
        self.panel.show(rows: self.rows.count, under: anchor, of: window)
    }

    // MARK: - Choosing

    /// Handles a command of the text view while the list shows. Returns whether the text view should ignore it.
    internal func handle(_ command: Selector) -> Bool {
        guard self.mention != nil, self.panel.isShown == true else {
            return false
        }
        switch command {
            case #selector(NSResponder.moveDown(_:)):
                self.moveSelection(by: 1)
            case #selector(NSResponder.moveUp(_:)):
                self.moveSelection(by: -1)
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
                guard self.choose() == true else {
                    self.close()
                    return false
                }
            case #selector(NSResponder.cancelOperation(_:)), #selector(NSTextView.complete(_:)):
                self.close()
            default:
                return false
        }
        return true
    }

    private var selectedName: String? {
        let row = self.panel.tableView.selectedRow
        return self.rows.indices.contains(row) == true ? self.rows[row].name : nil
    }

    private func moveSelection(by offset: Int) -> Void {
        let row = min(max(self.panel.tableView.selectedRow + offset, 0), self.rows.count - 1)
        self.panel.tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        self.panel.tableView.scrollRowToVisible(row)
    }

    @objc internal func clicked(_ sender: Any?) -> Void {
        _ = self.choose()
    }

    /// Replaces what is typed with the selected name and a space, as one edit to undo. Returns false when there is no name to
    /// choose.
    private func choose() -> Bool {
        guard let name = self.selectedName, let textView = self.textView, let mention = self.mention, let text = textView.textStorage?.mutableString else {
            return false
        }
        self.close()
        let end = mention.range.upperBound
        let isBeforeSpace = end < text.length && text.character(at: end) == 0x20
        textView.breakUndoCoalescing()
        textView.insertText("\(mention.kind.rawValue)\(name)" + (isBeforeSpace == true ? "" : " "), replacementRange: mention.range)
        textView.breakUndoCoalescing()
        return true
    }

    // MARK: - Table

    internal func numberOfRows(in tableView: NSTableView) -> Int {
        return self.rows.count
    }

    internal func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        return self.rows[row].name != nil
    }

    internal func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return MentionRowView()
    }

    internal func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch self.rows[row] {
            case .existing(let name):
                return MentionCellView(text: name, symbol: self.kind == .context ? "at" : "number")
            case .create(let name):
                return MentionCellView(text: String(localized: "Create “\(String(self.kind.rawValue))\(name)”"), symbol: "plus")
            case .hint:
                let text = self.kind == .context ? String(localized: "Type a name for a new context") : String(localized: "Type a name for a new tag")
                return MentionCellView(text: text, symbol: nil)
        }
    }
}

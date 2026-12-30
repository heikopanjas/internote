import AppKit

/// Offers contexts and tags while they are typed into a text view: `@` or `#` opens a list under the caret, further typing
/// narrows it, and Return, Tab, or a click choose a name.
///
/// A chosen name, or a typed one the caret left, is taken out of the text and handed to the owner, which adds it to the note's
/// file tags. After Escape what was typed stays in the text as ordinary text. The text view's delegate forwards its changes and
/// commands. The list never takes the focus, so typing goes on in the text. It opens only when the sign itself is typed, so
/// other words with a sign in the text stay as they are.
///
/// Elsewhere it only offers names the notes have, and a typed one just stays: in a query a chosen name is completed in place, and in an AI
/// message it leaves the text for the message's attachments.
@MainActor
internal final class MentionPicker: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    internal enum Use {
        /// Gives a note contexts and tags, new ones too.
        case marking
        /// Writes names into a structured query.
        case completing
        /// Attaches the notes of a context or a tag to an AI message.
        case attaching
    }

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
    /// Called with a name that was just taken out of the text.
    internal var onTake: (Mention) -> Void = { _ in }
    internal let panel = MentionPickerPanel()
    /// The mention being typed while the picker follows it.
    internal private(set) var mention: Mention.Typed?
    /// The table is told about every change, also when the list closes: AppKit may still lay out a closed list and would ask for
    /// rows that are gone.
    internal private(set) var rows: [Row] = [] {
        didSet {
            self.panel.tableView.reloadData()
        }
    }
    internal private(set) var loadTask: Task<Void, Never>?
    /// Takes a finished name out of the text once the change or selection that finished it is done.
    internal private(set) var takeTask: Task<Void, Never>?
    /// A finished name that is still in the text.
    private var finished: Mention.Typed?
    /// How much text is after the caret. Typing and deleting a name leave it alone; anything else ends the name.
    private var textAfter = 0

    private weak var textView: NSTextView?
    private let use: Use
    /// What the list offers; stays after it closed.
    private var kind = Mention.Kind.context
    /// The names to choose from; nil until they are read.
    private var names: [String]?
    /// Counts the lists that opened and closed, so names that arrive late are not shown in another one.
    private var loadCount = 0

    internal init(textView: NSTextView, use: Use = .marking) {
        self.textView = textView
        self.use = use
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
        if self.mention == nil, let mention = self.unfinished(), mention.name.isEmpty == true, textView.window?.firstResponder === textView,
            self.canStart(at: mention.range.location, of: textView) == true
        {
            self.open(mention, in: textView)
        }
        else {
            self.follow()
        }
    }

    /// Whether a sign at this place starts a name: outside org markup, or in a query outside quotes.
    private func canStart(at location: Int, of textView: NSTextView) -> Bool {
        let text = textView.string as NSString
        return self.use == .completing ? QueryToken.isInPhrase(at: location, of: text) == false : Mention.canStart(in: text, at: location)
    }

    /// Keeps an open list with the mention at the caret, and finishes the mention when the caret left it. A composition, such as a dead
    /// key's, is waited for.
    internal func follow() -> Void {
        guard let mention = self.mention, let textView = self.textView, textView.hasMarkedText() == false else {
            return
        }
        guard let current = self.unfinished(), Self.lengthAfterCaret(in: textView) == self.textAfter, current.range.location == mention.range.location,
            current.kind == mention.kind
        else {
            self.leave()
            return
        }
        self.mention = current
        self.update()
    }

    private static func lengthAfterCaret(in textView: NSTextView) -> Int {
        return (textView.string as NSString).length - textView.selectedRange().location
    }

    private func unfinished() -> Mention.Typed? {
        guard let textView = self.textView, textView.selectedRange().length == 0, let text = textView.textStorage?.mutableString else {
            return nil
        }
        return Mention.unfinished(in: text, caret: textView.selectedRange().location)
    }

    private func open(_ mention: Mention.Typed, in textView: NSTextView) -> Void {
        self.mention = mention
        self.kind = mention.kind
        self.textAfter = Self.lengthAfterCaret(in: textView)
        self.names = nil
        self.loadCount += 1
        let number = self.loadCount
        NotificationCenter.default.addObserver(self, selector: #selector(self.windowDidResignKey(_:)), name: NSWindow.didResignKeyNotification, object: textView.window)
        if let clipView = textView.enclosingScrollView?.contentView {
            clipView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(self.didScroll(_:)), name: NSView.boundsDidChangeNotification, object: clipView)
        }
        self.loadTask = Task {
            let names = await self.suggestions().names(mention.kind).map(Mention.normalized).filter(Mention.isName)
            // The list may have closed meanwhile, and another one opened, also at the same place.
            if number == self.loadCount {
                self.names = Mention.unique(names).sorted { Mention.key($0) < Mention.key($1) }
                self.update()
            }
        }
    }

    internal func close() -> Void {
        guard self.mention != nil else {
            return
        }
        self.mention = nil
        self.loadCount += 1
        self.rows = []
        NotificationCenter.default.removeObserver(self)
        self.panel.dismiss()
    }

    /// Closes the list and takes the typed name out of the text as soon as the text view is done with what it is doing.
    internal func leave() -> Void {
        guard let mention = self.mention else {
            return
        }
        self.close()
        guard self.use == .marking else {
            return
        }
        self.finished = Mention.finished(mention)
        self.takeTask = Task {
            self.takeFinished()
        }
    }

    /// Closes the list and takes the typed name out of the text now, as before a draft is saved.
    internal func finish() -> Void {
        self.leave()
        self.takeFinished()
    }

    private func takeFinished() -> Void {
        guard let typed = self.finished, let textView = self.textView else {
            return
        }
        self.finished = nil
        let text = textView.string as NSString
        if self.isEnabled() == true, textView.hasMarkedText() == false, typed.range.upperBound <= text.length,
            text.substring(with: typed.range) == "\(typed.kind.rawValue)\(typed.name)"
        {
            self.take(Mention(kind: typed.kind, name: typed.name), typedIn: typed.range, of: textView, isChosen: false)
        }
    }

    /// Takes a name out of the text, as one edit to undo, with the space after it. Without one, the space before it goes,
    /// unless it belongs to list or heading markup, or the name was chosen and typing goes on there.
    private func take(_ mention: Mention, typedIn typed: NSRange, of textView: NSTextView, isChosen: Bool) -> Void {
        let text = textView.string as NSString
        let line = text.paragraphRange(for: typed)
        let before = text.substring(with: NSRange(location: line.location, length: typed.location - line.location))
        let isAfterMarkup = ListMarkup.isMarkup(before) == true || before.wholeMatch(of: /\*+ (?:(?:TODO|DONE) )?/) != nil
        var range = typed
        if typed.upperBound < text.length, text.character(at: typed.upperBound) == 0x20 {
            range.length += 1
        }
        else if isChosen == false, before.hasSuffix(" ") == true, isAfterMarkup == false {
            range = NSRange(location: typed.location - 1, length: typed.length + 1)
        }
        textView.breakUndoCoalescing()
        if textView.shouldChangeText(in: range, replacementString: "") == true {
            textView.textStorage?.replaceCharacters(in: range, with: "")
            textView.didChangeText()
        }
        textView.breakUndoCoalescing()
        self.onTake(mention)
    }

    /// Writes the whole name in place of the typed part, and at the end of the text a space to go on after it.
    private func complete(_ mention: Mention.Typed, with name: String, in textView: NSTextView) -> Void {
        let isAtEnd = mention.range.upperBound == (textView.string as NSString).length
        textView.insertText("\(mention.kind.rawValue)\(name)\(isAtEnd == true ? " " : "")", replacementRange: mention.range)
    }

    @objc private func windowDidResignKey(_ notification: Notification) {
        self.leave()
    }

    @objc private func didScroll(_ notification: Notification) {
        self.place()
    }

    // MARK: - The list

    /// The rows for what is typed: names starting with it, then names containing it, ignoring case and accents, and at last a
    /// new name when none is the same. For anything but marking a note there are only the names the notes have.
    internal static func rows(for typed: String, in names: [String], use: Use = .marking) -> [Row] {
        let typed = Mention.normalized(typed)
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var starting: [String] = []
        var containing: [String] = []
        for name in names {
            if typed.isEmpty == true || name.range(of: typed, options: options.union(.anchored)) != nil {
                starting.append(name)
            }
            else if name.range(of: typed, options: options) != nil {
                containing.append(name)
            }
        }
        let rows = (starting + containing).map(Row.existing)
        guard use == .marking else {
            return rows
        }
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
        self.rows = Self.rows(for: mention.name, in: names, use: self.use)
        self.panel.tableView.selectRowIndexes(self.rows.first?.name == nil ? IndexSet() : IndexSet(integer: 0), byExtendingSelection: false)
        self.place()
    }

    /// Puts the list under the mention's sign, or finishes the mention when the sign scrolled out of view.
    private func place() -> Void {
        guard let textView = self.textView, let window = textView.window, let mention = self.mention, self.rows.isEmpty == false else {
            self.panel.dismiss()
            return
        }
        let anchor = textView.firstRect(forCharacterRange: NSRange(location: mention.range.location, length: 1), actualRange: nil)
        let visible = window.convertToScreen(textView.convert(textView.visibleRect, to: nil))
        guard anchor.intersects(visible) == true else {
            self.leave()
            return
        }
        self.panel.show(rows: self.rows.count, under: anchor, of: window)
    }

    // MARK: - Choosing

    /// Handles a command of the text view while the list shows, or Escape while its names are still being read. Returns whether the text
    /// view should ignore it.
    internal func handle(_ command: Selector) -> Bool {
        let isLoading = self.names == nil && command == #selector(NSResponder.cancelOperation(_:))
        guard self.mention != nil, self.panel.isShown == true || isLoading == true else {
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

    /// Takes what is typed out of the text and hands over the selected name. Returns false when there is no name to choose.
    private func choose() -> Bool {
        guard let name = self.selectedName, let textView = self.textView, let mention = self.mention else {
            return false
        }
        self.close()
        if self.use == .completing {
            self.complete(mention, with: name, in: textView)
        }
        else {
            self.take(Mention(kind: mention.kind, name: name), typedIn: mention.range, of: textView, isChosen: true)
        }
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
                return MentionCellView(text: Mention.displayName(name), symbol: self.kind.symbolName)
            case .create(let name):
                return MentionCellView(text: String(localized: "Create “\(String(self.kind.rawValue))\(Mention.displayName(name))”"), symbol: "plus")
            case .hint:
                let text = self.kind == .context ? String(localized: "Type a name for a new context") : String(localized: "Type a name for a new tag")
                return MentionCellView(text: text, symbol: nil)
        }
    }
}

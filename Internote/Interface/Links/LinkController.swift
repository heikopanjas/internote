import AppKit

/// The popup that makes a link (⌘L), at the caret: a field that finds notes while the user types, and takes web addresses.
///
/// Return links to the selected note. Tab shows its headings instead, which typing narrows, and ⇧Tab goes back to the notes. Escape closes the popup
/// and changes nothing.
@MainActor
internal final class LinkController: NSObject, NSTextFieldDelegate, WindowPopup {
    /// More notes than anyone reads through; typing finds the others.
    internal static let maximumNotes = 50

    internal let panel: FieldPopupPanel
    internal let list = PopupListView(label: String(localized: "Notes and headings"))
    /// The index to search. With another one, what was found so far belongs to other notes, also when their paths are the same.
    internal var store: NoteIndexStore? {
        didSet {
            if self.store !== oldValue {
                self.close()
                self.forget()
            }
        }
    }
    /// The path of the open note, which comes first, for links within it; nil in the New Note panel.
    internal var openNote: () -> String? = { nil }
    /// The headings of the note at a path.
    internal var headings: (String) -> [NoteHeading] = { _ in [] }
    /// Called with what the user chose, after the popup closed.
    internal var onChoose: (LinkChoice) -> Void = { _ in }
    internal private(set) var choices: [LinkChoice] = []
    /// The note whose headings show; nil while notes do.
    internal private(set) var note: NoteSummary?
    internal private(set) var loadTask: Task<Void, Never>?
    internal private(set) var chooseTask: Task<Void, Never>?
    /// Counts the searches, so what belongs to an earlier one, or to an earlier popup, is told apart.
    private var loadCount = 0
    /// Whether the last search couldn't read the index.
    private var hasFailed = false
    /// What was typed to find the note whose headings show.
    private var noteText = ""

    internal init(isFloating: Bool = false) {
        self.panel = FieldPopupPanel(title: String(localized: "Link"), symbol: "link", contentHeight: PopupListView.statusHeight, isFloating: isFloating)
        super.init()
        self.panel.field.delegate = self
        self.panel.onClose = { [weak self] in
            self?.close()
        }
        self.list.onClick = { [weak self] row in
            if let self = self {
                self.choose(self.choices[row])
            }
        }
        self.list.fill(self.panel.content)
    }

    // MARK: - Opening and closing

    /// Opens the popup at a place on the screen, empty: each link is another one.
    internal func show(over window: NSWindow, at place: @escaping () -> NSRect?) -> Void {
        self.forget()
        self.panel.show(over: window, at: place, needing: PopupListView.statusHeight + PopupListView.padding + CGFloat(PopupListView.maximumRows) * QueryResultView.height)
        self.search()
    }

    internal func close() -> Void {
        if self.isShown == true {
            // What is still searched for has nowhere to show.
            self.loadCount += 1
            self.panel.dismiss()
        }
    }

    /// Starts over with nothing typed and nothing found. What is still searched for doesn't count anymore.
    private func forget() -> Void {
        self.loadCount += 1
        self.note = nil
        self.noteText = ""
        self.panel.field.stringValue = ""
        self.showPlaceholder()
        self.show([])
    }

    // MARK: - Finding

    internal func controlTextDidChange(_ notification: Notification) {
        self.search()
    }

    /// Finds what is typed: headings at once, notes in the index. Only the latest search shows.
    private func search() -> Void {
        self.loadCount += 1
        let number = self.loadCount
        let text = self.panel.field.stringValue
        self.loadTask?.cancel()
        self.hasFailed = false
        if let note = self.note {
            self.show(Self.matching(text, in: self.headings(note.path)).map { .heading($0, in: note) })
            return
        }
        let address = LinkAddress.address(text).map { [LinkChoice.address($0)] } ?? []
        let store = self.store
        self.loadTask = Task {
            // Without an index there are no notes to find.
            let found = store == nil ? [] : try? await store?.search(text, in: .all)
            if number == self.loadCount {
                self.hasFailed = found == nil
                self.show(address + self.sorted(found ?? [], isSearch: text.isEmpty == false).map { .note($0) })
            }
        }
    }

    /// Without a search the open note comes before the newest ones.
    private func sorted(_ notes: [NoteSummary], isSearch: Bool) -> [NoteSummary] {
        let open = isSearch == true ? nil : self.openNote().flatMap { path in notes.first { $0.path == path } }
        return Array(([open].compactMap(\.self) + notes.filter { $0.path != open?.path }).prefix(Self.maximumNotes))
    }

    /// The headings with every word that is typed.
    private static func matching(_ text: String, in headings: [NoteHeading]) -> [NoteHeading] {
        let words = text.split(whereSeparator: \.isWhitespace)
        return headings.filter { heading in words.allSatisfy { heading.title.localizedStandardContains($0) } }
    }

    private func show(_ choices: [LinkChoice]) -> Void {
        self.choices = choices
        let height = self.note == nil ? QueryResultView.height : LinkRowView.height
        self.list.show(choices.map(Self.row), height: height, selecting: 0, in: self.panel)
        self.list.keysLabel.stringValue = self.note == nil ? String(localized: "↩ Link   ⇥ Headings") : String(localized: "↩ Link   ⇧⇥ Notes")
        self.list.say(self.status, isError: self.hasFailed, isShown: self.isShown)
    }

    private static func row(_ choice: LinkChoice) -> PopupListView.Row {
        switch choice {
            case .address(let address):
                return PopupListView.Row(makeView: { LinkRowView(title: address, symbol: address.hasPrefix("mailto:") == true ? "envelope" : "globe") }, spoken: address)
            case .note(let note):
                return PopupListView.Row(note: note)
            case .heading(let heading, _):
                return PopupListView.Row(makeView: { LinkRowView(title: heading.title, symbol: "asterisk", level: heading.level) }, spoken: heading.title)
        }
    }

    private var status: String {
        if self.note != nil {
            return self.choices.count == 1
                ? String(localized: "1 heading") : self.choices.isEmpty == true ? String(localized: "No headings") : String(localized: "\(self.choices.count) headings")
        }
        guard self.hasFailed == false else {
            return self.choices.isEmpty == true
                ? String(localized: "The search didn't work. Press Return to try again.") : String(localized: "The search for notes didn't work.")
        }
        return self.choices.isEmpty == true && self.panel.field.stringValue.isEmpty == false
            ? String(localized: "No notes") : String(localized: "Type to find a note, or enter a web address")
    }

    private func showPlaceholder() -> Void {
        self.panel.field.placeholderString = self.note.map { String(localized: "Headings in “\($0.title)”") } ?? String(localized: "Link to a note or a web address")
    }

    // MARK: - Choosing

    private var selected: LinkChoice? {
        return self.list.selectedRow.map { self.choices[$0] }
    }

    internal func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
            case #selector(NSResponder.moveDown(_:)):
                self.list.moveSelection(by: 1)
            case #selector(NSResponder.moveUp(_:)):
                self.list.moveSelection(by: -1)
            case #selector(NSResponder.insertNewline(_:)):
                self.afterSearching { controller in
                    if let choice = controller.selected {
                        controller.choose(choice)
                    }
                    else if controller.hasFailed == true {
                        controller.search()
                    }
                }
            case #selector(NSResponder.insertTab(_:)):
                self.afterSearching { controller in
                    if case .note(let note) = controller.selected {
                        controller.noteText = controller.panel.field.stringValue
                        controller.go(to: note, typing: "")
                    }
                }
            case #selector(NSResponder.insertBacktab(_:)):
                if self.note != nil {
                    self.go(to: nil, typing: self.noteText)
                }
            case #selector(NSResponder.cancelOperation(_:)):
                self.close()
            default:
                return false
        }
        return true
    }

    /// The selection is only right once the search for what is typed is done. The key was pressed for that search: when another one follows, or the
    /// popup closes, it does nothing, also when the popup is open again by then.
    private func afterSearching(_ action: @escaping (LinkController) -> Void) -> Void {
        let search = self.loadTask
        let number = self.loadCount
        self.chooseTask = Task {
            await search?.value
            if self.isShown == true, number == self.loadCount {
                action(self)
            }
        }
    }

    private func go(to note: NoteSummary?, typing text: String) -> Void {
        self.note = note
        self.panel.field.stringValue = text
        self.panel.field.selectText(nil)
        self.showPlaceholder()
        self.search()
    }

    private func choose(_ choice: LinkChoice) -> Void {
        self.close()
        self.onChoose(choice)
    }
}

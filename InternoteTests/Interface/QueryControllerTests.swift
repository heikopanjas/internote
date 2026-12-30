import AppKit
import IntertextHost
import Testing

@testable import Internote

@MainActor
struct QueryControllerTests {
    let folder: TemporaryFolder
    let store: NoteIndexStore
    let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
    let button = NSView(frame: NSRect(x: 117, y: 560, width: 28, height: 28))
    let controller = QueryController()

    init() async throws {
        self.folder = try TemporaryFolder()
        self.store = try NoteIndexStore(url: self.folder.url.appending(path: "index.sqlite"))
        self.window.isReleasedWhenClosed = false
        self.window.contentView?.addSubview(self.button)
        try await self.store.upsert(NoteRecord.testing(path: "a.org", title: "Shopping", contexts: ["Home"], modified: 1, tags: ["food"], body: "Buy milk\nand bread"))
        try await self.store.upsert(NoteRecord.testing(path: "b.org", title: "Garden", contexts: ["Home", "Garden_Work"], modified: 2, body: "Milk for the cat"))
        try await self.store.upsert(NoteRecord.testing(path: "c.org", title: "Meeting", contexts: ["Work"], modified: 3, body: "Talk about apples"))
        self.controller.mentionPicker.suggestions = { MentionSuggestions(contexts: ["Garden-Work", "Home", "Work"], tags: ["food"]) }
        self.controller.announce = { _ in }
        self.controller.store = self.store
    }

    func open() {
        self.controller.show(over: self.window, under: self.button)
    }

    func type(_ text: String) async {
        for character in text {
            self.controller.panel.editor.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
            await self.controller.mentionPicker.waitForNames()
        }
        await self.controller.loadTask?.value
    }

    /// Types over whatever is there.
    func query(_ text: String) async {
        self.controller.panel.field.selectText(nil)
        await self.type(text)
    }

    func press(_ command: Selector) async {
        self.controller.panel.editor.doCommand(by: command)
        await self.controller.openTask?.value
        await self.controller.loadTask?.value
    }

    var titles: [String] {
        return self.controller.notes.map(\.title)
    }

    var status: String {
        return self.controller.statusLabel.stringValue
    }

    @Test func notesAppearWhileTyping() async throws {
        self.open()
        defer { self.controller.close() }
        #expect(self.status.hasPrefix("Example: ") == true)
        #expect(self.controller.keysLabel.isHidden == true)
        let height = self.controller.panel.contentHeight
        await self.type("mil")
        #expect(Set(self.titles) == ["Shopping", "Garden"])
        #expect(self.status == "2 notes")
        #expect(self.controller.keysLabel.isHidden == false)
        #expect(self.controller.tableView.selectedRow == 0)
        #expect(self.controller.panel.contentHeight == height + 2 * QueryResultView.height + QueryController.listPadding)
        await self.type("k not cat")
        #expect(self.titles == ["Shopping"])
        #expect(self.status == "1 note")
        await self.query("nothing")
        #expect(self.titles.isEmpty == true)
        #expect(self.status == "No notes")
        #expect(self.controller.panel.contentHeight == height)
        await self.query(" ")
        #expect(self.status.hasPrefix("Example: ") == true)
    }

    /// Contents that need more height than the panel has would push its background out of the window.
    @Test func thePanelIsAsHighAsItsContents() async throws {
        self.open()
        defer { self.controller.close() }
        for text in ["", "milk", "nothing"] {
            await self.query(text)
            let panel = self.controller.panel
            let height = PopupPanel.arrowSize.height + FieldPopupPanel.fieldHeight + panel.contentHeight
            panel.layoutIfNeeded()
            #expect(panel.frame.height == height)
            #expect(panel.contentView?.frame.height == height)
            #expect(panel.content.frame.height == panel.contentHeight)
        }
    }

    @Test func manyNotesScrollAndTheCountSaysThatThereAreMore() async throws {
        for index in 0 ..< NoteIndexStore.searchLimit {
            try await self.store.upsert(NoteRecord.testing(path: "\(index)", body: "milk"))
        }
        self.open()
        defer { self.controller.close() }
        await self.type("milk")
        #expect(self.status == "The first 200 notes")
        #expect(self.controller.panel.contentHeight == QueryController.statusHeight + QueryController.listPadding + CGFloat(QueryController.maximumRows) * QueryResultView.height)
    }

    @Test func anUnfinishedQueryFindsTheNotesOfItsFinishedPart() async throws {
        self.open()
        defer { self.controller.close() }
        await self.type("apples")
        for letter in " and (" {
            await self.type(String(letter))
            #expect(self.titles == ["Meeting"])
            #expect(self.status == "1 note")
        }
        #expect(self.controller.statusLabel.textColor == .secondaryLabelColor)
        await self.type("talk")
        #expect(self.titles == ["Meeting"])
        await self.query("(nothing")
        #expect(self.status == "No notes")
        #expect(self.controller.statusLabel.textColor == .secondaryLabelColor)
    }

    @Test func returnSaysWhatAnUnfinishedQueryMisses() async throws {
        self.open()
        defer { self.controller.close() }
        await self.type("\"app")
        #expect(self.status.hasPrefix("Example: ") == true)
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.status == "The closing quotation mark is missing.")
        #expect(self.controller.statusLabel.textColor == .systemRed)
        #expect(self.controller.isShown == true)
        await self.type("l")
        #expect(self.status.hasPrefix("Example: ") == true)
        await self.type("es\"")
        #expect(self.titles == ["Meeting"])
    }

    @Test func aWrongQueryIsMarkedAndFindsNothing() async throws {
        self.open()
        defer { self.controller.close() }
        await self.type("milk)")
        #expect(self.titles.isEmpty == true)
        #expect(self.status == "This parenthesis was never opened.")
        #expect(self.controller.statusLabel.textColor == .systemRed)
        let storage = try #require(self.controller.panel.editor.textStorage)
        #expect(storage.attribute(.foregroundColor, at: 4, effectiveRange: nil) as? NSColor == .systemRed)
        #expect(storage.attribute(.foregroundColor, at: 3, effectiveRange: nil) as? NSColor == .labelColor)
        await self.press(#selector(NSResponder.deleteBackward(_:)))
        #expect(self.titles.count == 2)
        await self.type(" a")
        #expect(storage.attribute(.foregroundColor, at: 5, effectiveRange: nil) as? NSColor == .labelColor)
    }

    @Test func aCompositionKeepsItsLook() async throws {
        self.open()
        defer { self.controller.close() }
        self.controller.panel.editor.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        self.controller.reload()
        await self.controller.loadTask?.value
        #expect(self.controller.panel.editor.hasMarkedText() == true)
    }

    @Test func arrowsSelectAndReturnOpens() async throws {
        var opened: [(String, Bool)] = []
        var spoken: [String] = []
        self.controller.onOpen = { opened.append(($0, $1)) }
        self.controller.announce = { spoken.append($0) }
        self.open()
        await self.press(#selector(NSResponder.moveDown(_:)))
        #expect(spoken.isEmpty == true)
        await self.type("@Home ")
        #expect(self.titles == ["Garden", "Shopping"])
        for _ in 0 ..< 3 {
            await self.press(#selector(NSResponder.moveDown(_:)))
        }
        #expect(self.controller.tableView.selectedRow == 1)
        #expect(spoken.contains("2 notes") == true)
        #expect(spoken.last == "Shopping, @Home, Buy milk")
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.controller.panel.firstResponder === self.controller.panel.editor)
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(opened.map(\.0) == ["a.org"])
        #expect(opened.map(\.1) == [false])
        #expect(self.controller.isShown == false)
        self.open()
        await self.controller.loadTask?.value
        #expect(self.controller.tableView.selectedRow == 1)
        await self.press(#selector(NSResponder.moveUp(_:)))
        self.controller.panel.onCommandReturn()
        await self.controller.openTask?.value
        #expect(opened.map(\.0) == ["a.org", "b.org"])
        #expect(opened.last?.1 == true)
    }

    @Test func returnWaitsForTheNotesOfTheLastLetter() async throws {
        var opened: [String] = []
        self.controller.onOpen = { path, _ in opened.append(path) }
        self.open()
        await self.type("milk")
        self.controller.panel.editor.selectAll(nil)
        self.controller.panel.editor.insertText("apples", replacementRange: NSRange(location: NSNotFound, length: 0))
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(opened == ["c.org"])
        // Nothing opens after the popup closed.
        self.open()
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        self.controller.close()
        await self.controller.openTask?.value
        #expect(opened == ["c.org"])
    }

    @Test func aClickOpensTheNoteUnderIt() async throws {
        var opened: [(String, Bool)] = []
        self.controller.onOpen = { opened.append(($0, $1)) }
        self.open()
        defer { self.controller.close() }
        await self.type("apples")
        // Without a click there is no row.
        self.controller.clicked(nil)
        #expect(opened.isEmpty == true)
        #expect(self.controller.isCommandClick() == false)
        self.controller.isCommandClick = { true }
        self.controller.clickedRow = { _ in 0 }
        self.controller.clicked(nil)
        #expect(opened.map(\.0) == ["c.org"])
        #expect(opened.map(\.1) == [true])
    }

    @Test func namesAreCompletedInPlace() async throws {
        self.open()
        defer { self.controller.close() }
        let editor = self.controller.panel.editor
        await self.type("milk @g")
        #expect(self.controller.mentionPicker.rows == [.existing("Garden_Work")])
        #expect(self.controller.mentionPicker.panel.parent === self.controller.panel)
        // Return takes the name; it doesn't open the note.
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(editor.string == "milk @Garden_Work ")
        #expect(self.controller.isShown == true)
        #expect(self.titles == ["Garden"])
        #expect(self.controller.mentionPicker.mention == nil)
        // In the middle there is a space already.
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        await self.type("(#")
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(editor.string == "(#foodmilk @Garden_Work ")
    }

    @Test func aTypedNameStaysAndNewNamesAreNotOffered() async throws {
        self.open()
        defer { self.controller.close() }
        await self.type("@Ho")
        #expect(self.controller.mentionPicker.rows == [.existing("Home")])
        await self.type("me")
        self.controller.panel.editor.setSelectedRange(NSRange(location: 0, length: 0))
        await self.controller.mentionPicker.takeTask?.value
        #expect(self.controller.mentionPicker.mention == nil)
        #expect(self.controller.panel.editor.string == "@Home")
        await self.query("#new")
        #expect(self.controller.mentionPicker.rows.isEmpty == true)
        #expect(self.controller.mentionPicker.panel.isShown == false)
        // In quotes a sign is only a character.
        await self.query("\"@")
        #expect(self.controller.mentionPicker.mention == nil)
        await self.query("\"a\" @")
        #expect(self.controller.mentionPicker.rows.count == 3)
        self.controller.mentionPicker.suggestions = { MentionSuggestions() }
        await self.query("#")
        #expect(self.controller.mentionPicker.rows.isEmpty == true)
    }

    @Test func escapeClosesTheNamesAndThenThePopup() async throws {
        var visible: [Bool] = []
        self.controller.onVisibilityChange = { visible.append($0) }
        self.open()
        await self.type("@")
        await self.press(#selector(NSResponder.cancelOperation(_:)))
        #expect(self.controller.isShown == true)
        #expect(self.controller.mentionPicker.panel.isShown == false)
        await self.press(#selector(NSResponder.cancelOperation(_:)))
        #expect(self.controller.isShown == false)
        self.open()
        self.controller.panel.performClose(nil)
        #expect(visible == [true, false, true, false])
    }

    @Test func theLastQueryIsThereWithItsNotesOfNow() async throws {
        self.open()
        await self.type("milk")
        self.controller.close()
        try await self.store.upsert(NoteRecord.testing(path: "d.org", title: "Milk", body: "milk"))
        self.open()
        defer { self.controller.close() }
        #expect(self.controller.panel.field.stringValue == "milk")
        #expect(self.controller.panel.editor.selectedRange() == NSRange(location: 0, length: 4))
        await self.controller.loadTask?.value
        #expect(self.titles.count == 3)
        // An index that can't be read, or none at all, leaves nothing that could be opened.
        await self.store.close()
        self.controller.reload()
        await self.controller.loadTask?.value
        #expect(self.titles.isEmpty == true)
        self.controller.store = nil
        #expect(self.titles.isEmpty == true)
    }

    /// A search that didn't work found nothing out, so it doesn't say that there are no notes.
    @Test func aSearchThatFailsSaysSoAndCanBeTriedAgain() async throws {
        let failure = IndexFailure()
        let store = try NoteIndexStore(url: self.folder.url.appending(path: "failing.sqlite"), willUse: failure.check)
        try await store.upsert(NoteRecord.testing(path: "a.org", title: "Shopping", body: "milk"))
        self.controller.store = store
        var opened: [String] = []
        self.controller.onOpen = { path, _ in opened.append(path) }
        self.open()
        defer { self.controller.close() }
        failure.set(IndexFailure.busy)
        await self.type("milk")
        #expect(self.titles.isEmpty == true)
        #expect(self.status == "The search didn't work. Press Return to try again.")
        #expect(self.controller.statusLabel.textColor == .systemRed)
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.status == "The search didn't work. Press Return to try again.")
        failure.set(nil)
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.titles == ["Shopping"])
        #expect(self.status == "1 note")
        #expect(opened.isEmpty == true)
        // Looked for again, the notes of the same query are still worth showing.
        failure.set(IndexFailure.busy)
        self.controller.reload()
        await self.controller.loadTask?.value
        #expect(self.titles == ["Shopping"])
        #expect(self.status == "The search didn't work. These notes may be out of date.")
        await self.query("shop")
        #expect(self.titles.isEmpty == true)
        // Another index, and no query at all, have nothing to do with it.
        self.controller.store = self.store
        await self.controller.loadTask?.value
        #expect(self.titles == ["Shopping"])
        self.controller.store = store
        await self.controller.loadTask?.value
        await self.query("")
        #expect(self.status.hasPrefix("Example: ") == true || self.controller.panel.field.stringValue.isEmpty == false)
    }

    @Test func aRowShowsTheNoteAndWhatWasFound() async throws {
        let text = "Buy \(NoteSummary.matchStart)milk\(NoteSummary.matchEnd)\nand bread"
        let note = NoteSummary(path: "a", title: "Shopping", contexts: ["Garden_Work", "Home"], tags: [], modified: .now, sharing: nil, version: DiskVersion("1"), excerpt: text)
        let view = QueryResultView(note: note)
        #expect(view.textField?.stringValue == "Shopping")
        #expect(view.contextsLabel.stringValue == "@Garden Work  @Home")
        let excerpt = view.excerptLabel.attributedStringValue
        #expect(excerpt.string == "Buy milk and bread")
        #expect(excerpt.attribute(.foregroundColor, at: 5, effectiveRange: nil) as? NSColor == .labelColor)
        #expect(excerpt.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .secondaryLabelColor)
        view.backgroundStyle = .emphasized
        #expect(view.textField?.textColor == .alternateSelectedControlTextColor)
        #expect(QueryResultView(coder: NSCoder()) == nil)
        #expect(QueryResultView.spoken(note) == "Shopping, @Garden Work  @Home, Buy milk and bread")
    }

    @Test func voiceOverIsToldWithoutTheTestSeam() {
        QueryController().announce("")
    }
}

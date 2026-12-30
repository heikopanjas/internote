import AppKit
import IntertextHost
import Testing

@testable import Internote

@MainActor
struct LinkControllerTests {
    let folder: TemporaryFolder
    let store: NoteIndexStore
    let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 900, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
    let controller = LinkController()

    init() async throws {
        self.folder = try TemporaryFolder()
        self.store = try NoteIndexStore(url: self.folder.url.appending(path: "index.sqlite"))
        self.window.isReleasedWhenClosed = false
        try await self.store.upsert(NoteRecord.testing(path: "a.org", title: "Shopping", contexts: ["Home"], modified: 1, body: "Buy milk"))
        try await self.store.upsert(NoteRecord.testing(path: "b.org", title: "Garden", modified: 2, body: "Milk for the cat"))
        try await self.store.upsert(NoteRecord.testing(path: "c.org", title: "Meeting", modified: 3, body: "Talk"))
        self.controller.list.announce = { _ in }
        self.controller.store = self.store
        self.controller.headings = { path in
            path != "a.org"
                ? []
                : [("Bakery", 1), ("Bread rolls", 2), ("Market", 1)].enumerated().map {
                    NoteHeading(title: $1.0, level: $1.1, place: $0, id: nil, customID: nil, version: DiskVersion("1"))
                }
        }
    }

    func open() async {
        self.controller.show(over: self.window) { NSRect(x: 300, y: 400, width: 0, height: 20) }
        await self.controller.loadTask?.value
    }

    func type(_ text: String) async {
        self.controller.panel.editor.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        await self.controller.loadTask?.value
    }

    func press(_ command: Selector) async {
        self.controller.panel.editor.doCommand(by: command)
        await self.controller.chooseTask?.value
        await self.controller.loadTask?.value
    }

    var titles: [String] {
        return self.controller.choices.map { choice in
            if case .address(let address) = choice {
                return address
            }
            return choice.title ?? ""
        }
    }

    @Test func theNewestNotesAreThereAtOnce() async {
        await self.open()
        defer { self.controller.close() }
        #expect(self.titles == ["Meeting", "Garden", "Shopping"])
        #expect(self.controller.list.statusLabel.stringValue == "Type to find a note, or enter a web address")
        #expect(self.controller.list.keysLabel.stringValue == "↩ Link   ⇥ Headings")
        // The open note comes first, but a search has its own order.
        self.controller.close()
        self.controller.openNote = { "b.org" }
        await self.open()
        #expect(self.titles == ["Garden", "Meeting", "Shopping"])
        await self.type("mil")
        #expect(Set(self.titles) == ["Garden", "Shopping"])
        await self.type("nothing")
        #expect(self.titles.isEmpty == true)
        #expect(self.controller.list.statusLabel.stringValue == "No notes")
        // Opened again it starts over.
        self.controller.close()
        await self.open()
        #expect(self.controller.panel.field.stringValue == "")
        #expect(self.titles.count == 3)
        // Without an index there are only addresses.
        self.controller.close()
        self.controller.store = nil
        await self.open()
        await self.type("orgmode.org")
        #expect(self.titles == ["https://orgmode.org"])
    }

    @Test func returnChoosesAndEscapeDoesNot() async {
        var chosen: [LinkChoice] = []
        self.controller.onChoose = { chosen.append($0) }
        await self.open()
        await self.press(#selector(NSResponder.moveDown(_:)))
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(chosen.map(\.title) == ["Garden"])
        #expect(self.controller.isShown == false)
        await self.open()
        await self.press(#selector(NSResponder.cancelOperation(_:)))
        #expect(self.controller.isShown == false)
        // A click works too, and nothing happens for a key whose popup is gone.
        await self.open()
        self.controller.list.clickedRow = { _ in 2 }
        self.controller.list.clicked(nil)
        #expect(chosen.map(\.title) == ["Garden", "Shopping"])
        await self.open()
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        self.controller.panel.performClose(nil)
        await self.controller.chooseTask?.value
        #expect(chosen.count == 2)
        self.controller.close()
        // Without anything to choose Return does nothing.
        await self.open()
        await self.type("nothing")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.press(#selector(NSResponder.moveUp(_:)))
        #expect(self.controller.isShown == true)
        self.controller.close()
        LinkController().onChoose(.address("x"))
    }

    /// The same path in another folder is another note.
    @Test func anotherLibraryStartsOver() async throws {
        let other = try NoteIndexStore(url: self.folder.url.appending(path: "other.sqlite"))
        try await other.upsert(NoteRecord.testing(path: "a.org", title: "Anderes", modified: 1, body: "x"))
        var chosen: [LinkChoice] = []
        self.controller.onChoose = { chosen.append($0) }
        for command in [#selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:))] {
            self.controller.store = self.store
            await self.open()
            self.controller.panel.editor.insertText("shop", replacementRange: NSRange(location: NSNotFound, length: 0))
            let search = self.controller.loadTask
            self.controller.panel.editor.doCommand(by: command)
            let key = self.controller.chooseTask
            // Neither the search nor the key has come any further when the folder changes.
            self.controller.store = other
            #expect(self.controller.isShown == false)
            #expect(self.controller.choices.isEmpty == true)
            self.controller.show(over: self.window) { NSRect(x: 300, y: 400, width: 0, height: 20) }
            await search?.value
            await key?.value
            await self.controller.loadTask?.value
            #expect(self.titles == ["Anderes"])
            #expect(self.controller.note == nil)
            #expect(self.controller.isShown == true)
            self.controller.close()
        }
        #expect(chosen.isEmpty == true)
    }

    @Test func headingsOfAnotherLibraryAreForgotten() async throws {
        await self.open()
        await self.type("shop")
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.controller.note?.path == "a.org")
        // The same index is no change.
        self.controller.store = self.store
        #expect(self.controller.isShown == true)
        self.controller.store = nil
        #expect(self.controller.isShown == false)
        #expect(self.controller.note == nil)
        #expect(self.controller.choices.isEmpty == true)
        #expect(self.controller.panel.field.stringValue.isEmpty == true)
    }

    @Test func aSearchThatFailsSaysSoAndCanBeTriedAgain() async throws {
        let failure = IndexFailure()
        let failing = try NoteIndexStore(url: self.folder.url.appending(path: "failing.sqlite"), willUse: failure.check)
        try await failing.upsert(NoteRecord.testing(path: "a.org", title: "Shopping", body: "milk"))
        var chosen: [LinkChoice] = []
        self.controller.onChoose = { chosen.append($0) }
        self.controller.store = failing
        failure.set(IndexFailure.unreadable)
        await self.open()
        defer { self.controller.close() }
        #expect(self.controller.list.statusLabel.stringValue == "The search didn't work. Press Return to try again.")
        await self.type("orgmode.org")
        #expect(self.titles == ["https://orgmode.org"])
        #expect(self.controller.list.statusLabel.stringValue == "The search for notes didn't work.")
        self.controller.panel.field.selectText(nil)
        await self.type("milk")
        failure.set(nil)
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.titles == ["Shopping"])
        #expect(self.controller.list.statusLabel.stringValue == "Type to find a note, or enter a web address")
        #expect(chosen.isEmpty == true)
    }

    /// Return is about the search it was pressed for, not about one that follows.
    @Test func typingOnTakesReturnBack() async {
        var chosen: [LinkChoice] = []
        self.controller.onChoose = { chosen.append($0) }
        await self.open()
        defer { self.controller.close() }
        self.controller.panel.editor.insertText("shop", replacementRange: NSRange(location: NSNotFound, length: 0))
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await self.type("x")
        await self.controller.chooseTask?.value
        #expect(chosen.isEmpty == true)
        #expect(self.controller.isShown == true)
    }

    @Test func tabGoesIntoANoteAndBack() async throws {
        var chosen: [LinkChoice] = []
        self.controller.onChoose = { chosen.append($0) }
        await self.open()
        // There is nothing to go back to yet.
        await self.press(#selector(NSResponder.insertBacktab(_:)))
        #expect(self.controller.note == nil)
        await self.type("shop")
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.titles == ["Bakery", "Bread rolls", "Market"])
        #expect(self.controller.panel.field.stringValue == "")
        #expect(self.controller.panel.field.placeholderString == "Headings in “Shopping”")
        #expect(self.controller.list.statusLabel.stringValue == "3 headings")
        #expect(self.controller.list.keysLabel.stringValue == "↩ Link   ⇧⇥ Notes")
        await self.type("ROLL")
        #expect(self.titles == ["Bread rolls"])
        #expect(self.controller.list.statusLabel.stringValue == "1 heading")
        // A heading has none of its own.
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.titles == ["Bread rolls"])
        await self.press(#selector(NSResponder.insertBacktab(_:)))
        #expect(self.controller.panel.field.stringValue == "shop")
        #expect(self.titles == ["Shopping"])
        await self.press(#selector(NSResponder.insertTab(_:)))
        await self.press(#selector(NSResponder.moveDown(_:)))
        await self.press(#selector(NSResponder.insertNewline(_:)))
        guard case .heading(let heading, let note) = try #require(chosen.first) else {
            Issue.record("No heading was chosen.")
            return
        }
        #expect(heading.title == "Bread rolls")
        #expect(note.path == "a.org")
        // A note without any.
        await self.open()
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.controller.list.statusLabel.stringValue == "No headings")
        self.controller.close()
    }

    @Test func addressesComeFirst() async {
        var chosen: [LinkChoice] = []
        self.controller.onChoose = { chosen.append($0) }
        await self.open()
        await self.type("milk.org")
        #expect(self.titles.first == "https://milk.org")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(chosen == [.address("https://milk.org")])
        #expect(chosen.first?.title == nil)
        await self.open()
        await self.type("mailto:a@b.de")
        await self.press(#selector(NSResponder.selectAll(_:)))
        #expect(self.titles.first == "mailto:a@b.de")
        self.controller.close()
    }

    @Test func rowsFollowTheSelection() {
        let row = LinkRowView(title: "Bakery", symbol: "number", level: 2)
        #expect(row.textField?.stringValue == "Bakery")
        #expect(row.textField?.textColor == .labelColor)
        row.backgroundStyle = .emphasized
        #expect(row.textField?.textColor == .alternateSelectedControlTextColor)
        #expect(LinkRowView(coder: NSCoder()) == nil)
        #expect(PopupListView(coder: NSCoder()) == nil)
        PopupListView(label: "").onClick(0)
    }
}

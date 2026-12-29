import AppKit
import Testing

@testable import Internote

/// A note's sharing in the editor: read from the note's source, changed in the hidden header.
@MainActor
struct EditorSharingTests {
    static let header = ":PROPERTIES:\n:ID:       x\n:END:\n#+TITLE: Notiz\n"

    let notes: NoteFolder
    let recovery: TemporaryFolder
    let library: NotesLibrary
    let editor = NoteEditorController()

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
        self.library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        self.editor.library = self.library
        _ = self.editor.view
    }

    func open(_ source: String = EditorSharingTests.header + "\nText\n") async throws -> URL {
        let url = try self.notes.write("a.org", source)
        await self.library.scan()
        await self.editor.show(url).value
        return url
    }

    func source(_ url: URL) -> String? {
        return self.library.live.session.documents[url]?.text.string
    }

    @Test func aChoiceGoesIntoTheHeaderAndCanBeUndone() async throws {
        self.editor.set(sharing: .public)
        #expect(self.editor.canSetSharing == false)
        let url = try await self.open()
        let before = try #require(self.source(url))
        #expect(self.editor.sharing == nil)
        #expect(self.editor.canSetSharing == true)
        self.editor.header.sharingBadge.onChoose(.private)
        #expect(self.editor.header.sharingBadge.own == .private)
        let after = before.replacing("#+TITLE: Notiz\n", with: "#+TITLE: Notiz\n#+INTERNOTE_SHARING: private\n")
        #expect(self.source(url) == after)
        #expect(self.editor.sharing == .private)
        #expect(self.editor.textView.string == "Text\n")
        self.editor.noteUndoManager.undo()
        #expect(self.source(url) == before)
        #expect(self.editor.sharing == nil)
        self.editor.noteUndoManager.redo()
        #expect(self.source(url) == after)
        #expect(self.editor.sharing == .private)
        // The same again is no step to undo.
        self.editor.set(sharing: .private)
        self.editor.noteUndoManager.undo()
        #expect(self.editor.sharing == nil)
        self.editor.set(sharing: nil)
        #expect(self.source(url) == before)
        await self.editor.show(nil).value
        #expect(try self.notes.read("a.org") == before)
    }

    @Test func undoBringsBackWhatWasWritten() async throws {
        let written = ":PROPERTIES:\n:ID:       x\n:END:\n#+internote_sharing: Pubic\n\nText\n"
        let url = try await self.open(written)
        #expect(self.editor.sharing == .private)
        // As with events of their own, which the undo manager tells apart.
        let undoManager = self.editor.noteUndoManager
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        self.editor.set(sharing: .protected)
        undoManager.endUndoGrouping()
        #expect(self.editor.sharing == .protected)
        undoManager.beginUndoGrouping()
        self.editor.textView.insertText("Mehr ", replacementRange: NSRange(location: 0, length: 0))
        undoManager.endUndoGrouping()
        self.editor.noteUndoManager.undo()
        #expect(self.editor.textView.string == "Text\n")
        #expect(self.editor.sharing == .protected)
        self.editor.noteUndoManager.undo()
        #expect(self.source(url) == written)
        await self.editor.show(nil).value
    }

    @Test func theFirstChangeBringsAnID() async throws {
        let url = try await self.open("Text\n")
        self.editor.set(sharing: .public)
        #expect(try #require(self.source(url)).wholeMatch(of: /:PROPERTIES:\n:ID: \S+\n:END:\n#\+INTERNOTE_SHARING: public\nText\n/) != nil)
        #expect(self.editor.sharing == .public)
        #expect(self.editor.textView.string == "Text\n")
        await self.editor.show(nil).value
    }

    @Test func aChangeFromElsewhereShows() async throws {
        let url = try await self.open()
        self.library.onEvent = { self.editor.handle($0) }
        try self.notes.write("a.org", ":PROPERTIES:\n:ID:       x\n:END:\n#+TITLE: Notiz\n#+INTERNOTE_SHARING: protected\n\nText\n")
        await self.library.scan()
        #expect(self.source(url)?.contains("protected") == true)
        #expect(self.editor.sharing == .protected)
        await self.editor.show(nil).value
    }

    /// The source has the property itself.
    @Test func theSourceViewChangesItInTheText() async throws {
        let url = try await self.open()
        self.editor.toggleSource()
        #expect(self.editor.canSetSharing == false)
        self.editor.set(sharing: .private)
        #expect(self.source(url)?.contains("SHARING") == false)
        self.editor.textView.insertText("#+INTERNOTE_SHARING: public\n", replacementRange: NSRange(location: (Self.header as NSString).length, length: 0))
        self.editor.toggleSource()
        #expect(self.editor.sharing == .public)
        #expect(self.editor.canSetSharing == true)
        #expect(self.editor.header.sharingBadge.own == .public)
        self.editor.freeze()
        #expect(self.editor.header.sharingBadge.isEnabled == false)
        #expect(self.editor.canSetSharing == false)
        self.editor.set(sharing: .private)
        #expect(self.editor.sharing == .public)
        await self.editor.show(nil).value
    }
}

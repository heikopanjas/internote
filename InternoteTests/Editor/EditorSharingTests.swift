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
        #expect(self.editor.canEditHeader == false)
        let url = try await self.open()
        let before = try #require(self.source(url))
        #expect(self.editor.sharing == nil)
        #expect(self.editor.canEditHeader == true)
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

    /// Several lines mean the strictest of them, so undo has to bring back all, wherever they were and however they were written.
    @Test(
        arguments: [
            "#+INTERNOTE_SHARING: private\n#+TITLE: T\n#+INTERNOTE_SHARING: public\n", "#+INTERNOTE_SHARING: public\n#+internote_sharing:  Private \n#+TITLE: T\n",
            "#+INTERNOTE_SHARING:\r\n#+INTERNOTE_SHARING: public\r\n", "#+INTERNOTE_SHARING: privat\n#+INTERNOTE_SHARING: protected\n"
        ], [NoteSharing.protected, .public, nil])
    func undoNeverWeakensTheSharing(lines: String, sharing: NoteSharing?) async throws {
        let written = ":PROPERTIES:\n:ID:       x\n:END:\n\(lines)\nText\n"
        let url = try await self.open(written)
        #expect(self.editor.sharing == .private)
        self.editor.set(sharing: sharing)
        let changed = try #require(self.source(url))
        #expect(self.editor.sharing == sharing)
        self.editor.noteUndoManager.undo()
        #expect(self.source(url)?.utf8.elementsEqual(written.utf8) == true)
        #expect(self.editor.sharing == .private)
        #expect(await AttachmentCollector(library: self.library, store: nil, standardSharing: .public).attachments(for: [.note(url)]).withheld.count == 1)
        self.editor.noteUndoManager.redo()
        #expect(self.source(url) == changed)
        self.editor.noteUndoManager.undo()
        #expect(self.source(url)?.utf8.elementsEqual(written.utf8) == true)
        await self.editor.show(nil).value
    }

    @Test func undoAfterAnotherChangeOfTheHeaderIsNoLessStrict() async throws {
        let url = try await self.open(":PROPERTIES:\n:ID:       x\n:END:\n#+INTERNOTE_SHARING: private\n#+INTERNOTE_SHARING: public\n\nText\n")
        self.library.onEvent = { self.editor.handle($0) }
        self.editor.set(sharing: .protected)
        await self.library.save(url)
        // Another app changes the title, which the undo history doesn't know.
        try self.notes.write("a.org", ":PROPERTIES:\n:ID:       x\n:END:\n#+TITLE: Neu\n#+INTERNOTE_SHARING: protected\n\nText\n")
        await self.library.scan()
        self.editor.noteUndoManager.undo()
        #expect(self.editor.sharing == .private)
        #expect(self.source(url)?.contains("public") == false)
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

    /// The line above the text follows what is typed, and the file once it is saved. The source doesn't show it.
    @Test func theHeaderShowsTheSizeAndTheDates() async throws {
        let line = self.editor.header.propertyLine
        line.updateDelay = .milliseconds(1)
        self.editor.header.propertiesDisplay = PropertiesDisplay(places: [.modified: .header, .size: .both])
        #expect(line.isHidden == true)
        let url = try await self.open()
        await line.loadTask?.value
        let modified = { (url: URL) async throws -> String in
            let date = try #require(await NoteFiles.dates(of: url)).modified
            return "Modified \(date.formatted(date: .abbreviated, time: .shortened))"
        }
        #expect(line.shownText == "\(try await modified(url)) · 1 word")
        self.editor.textView.insertText("Mehr ", replacementRange: NSRange(location: 0, length: 0))
        await line.waitTask?.value
        await line.loadTask?.value
        #expect(line.shownText.hasSuffix(" · 2 words") == true)
        self.library.onEvent = { self.editor.handle($0) }
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: url.path(percentEncoded: false))
        await self.library.save(url)
        await line.waitTask?.value
        await line.loadTask?.value
        #expect(line.shownText == "\(try await modified(url)) · 2 words")
        self.editor.toggleSource()
        self.editor.textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))
        #expect(line.isHiddenOrHasHiddenAncestor == true)
        self.editor.toggleSource()
        #expect(line.isHiddenOrHasHiddenAncestor == false)
        await self.editor.show(nil).value
        #expect(line.isHidden == true)
    }

    /// The source has the property itself.
    @Test func theSourceViewChangesItInTheText() async throws {
        let url = try await self.open()
        self.editor.toggleSource()
        #expect(self.editor.canEditHeader == false)
        self.editor.set(sharing: .private)
        #expect(self.source(url)?.contains("SHARING") == false)
        self.editor.textView.insertText("#+INTERNOTE_SHARING: public\n", replacementRange: NSRange(location: (Self.header as NSString).length, length: 0))
        self.editor.toggleSource()
        #expect(self.editor.sharing == .public)
        #expect(self.editor.canEditHeader == true)
        #expect(self.editor.header.sharingBadge.own == .public)
        self.editor.isFrozen = true
        #expect(self.editor.header.sharingBadge.isEnabled == false)
        #expect(self.editor.canEditHeader == false)
        self.editor.set(sharing: .private)
        #expect(self.editor.sharing == .public)
        await self.editor.show(nil).value
    }
}

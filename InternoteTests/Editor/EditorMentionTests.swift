import AppKit
import Testing

@testable import Internote

/// Contexts and tags typed in the editor, with real key events in a window: they leave the text and join the file tags.
@MainActor
struct EditorMentionTests {
    static let header = ":PROPERTIES:\n:ID:       x\n:END:\n#+TITLE: Notiz\n"

    let notes: NoteFolder
    let recovery: TemporaryFolder
    let library: NotesLibrary
    let editor = NoteEditorController()
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
        self.library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        self.editor.library = self.library
        self.window.isReleasedWhenClosed = false
        self.window.contentViewController = self.editor
        self.editor.suggestions = { MentionSuggestions(contexts: ["Büro"], tags: ["kauf"]) }
    }

    /// Opens a note with the caret at `|`.
    func open(_ body: String, header: String = EditorMentionTests.header) async throws -> URL {
        let url = try self.notes.write("a.org", header + body.replacing("|", with: ""))
        await self.library.scan()
        await self.editor.show(url).value
        self.window.setContentSize(NSSize(width: 600, height: 400))
        self.window.makeFirstResponder(self.editor.textView)
        self.window.layoutIfNeeded()
        self.editor.textView.setSelectedRange(NSRange(location: body.components(separatedBy: "|")[0].utf16.count, length: 0))
        return url
    }

    func press(_ characters: String, code: UInt16 = 0) async throws {
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: self.window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
        self.editor.textView.keyDown(with: event)
        await self.editor.mentionPicker.loadTask?.value
        await self.editor.mentionPicker.takeTask?.value
    }

    func type(_ text: String) async throws {
        for character in text {
            try await self.press(String(character))
        }
    }

    func source(_ url: URL) -> String {
        return self.library.live.session.documents[url]?.text.string ?? ""
    }

    /// Typing reads the header anew only where a change can matter. Random edits show that it misses none.
    @Test(arguments: 0 ..< 6)
    func theHeaderFollowsEveryEditThatMatters(seed: Int) async throws {
        let pieces = [
            "* Kopf :kauf:\n", "** Noch einer :@Büro:rot:\n", "Ein Satz.\n", "\n", "#+FILETAGS: :grün:@Hof:\n", "#+begin_example\n", "#+end_example\n", "#+TITLE: Neu\n",
            "#+CATEGORY: Haus\n", ":kauf:", "*", " ", "* ", "#", "#+", "x", "- Punkt\n", ":PROPERTIES:\n", ":END:\n", "| a |\n", ""
        ]
        // The same edits in every run.
        var state = UInt64(seed + 1)
        let next = { (limit: Int) -> Int in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(limit))
        }
        _ = try await self.open((0 ..< 12).map { _ in pieces[next(pieces.count)] }.joined() + "|")
        let text = self.editor.textView
        let title = self.editor.titleView.textView
        for step in 0 ..< 60 {
            let length = (text.string as NSString).length
            let start = next(length + 1)
            let range = (text.string as NSString).rangeOfComposedCharacterSequences(for: NSRange(location: start, length: min(next(9), length - start)))
            if text.shouldChangeText(in: range, replacementString: pieces[next(pieces.count)]) == true {
                text.textStorage?.replaceCharacters(in: range, with: pieces[next(pieces.count)])
                text.didChangeText()
            }
            let shown = (self.editor.mentionBar.mentions.map(\.mention.orgTag), title.string)
            self.editor.followSource(force: true)
            #expect(shown == (self.editor.mentionBar.mentions.map(\.mention.orgTag), title.string), "seed \(seed), step \(step): \(text.string.debugDescription)")
        }
    }

    /// The text with `|` at the caret.
    var state: String {
        let text = self.editor.textView.string as NSString
        let caret = self.editor.textView.selectedRange().location
        return text.substring(to: caret) + "|" + text.substring(from: caret)
    }

    var listed: [String] {
        return self.editor.mentionBar.mentions.map(\.mention.orgTag)
    }

    @Test(arguments: [
        ("Milch|\n", " @home und", "Milch und|\n"), ("Milch|\n", " @home, und", "Milch, und|\n"), ("|Ei\n", "@home Milch", "Milch|Ei\n"), ("|Ei\n", "- @home- x", "- - x|Ei\n"),
        ("- [ ] |\n", "@home Ei", "- [ ] Ei|\n"), ("* TODO |\n", "@home.", "* TODO .|\n"), ("Milch| und\n", " @home ", "Milch | und\n")
    ])
    func aFinishedNameLeavesTheText(start: String, typed: String, end: String) async throws {
        let url = try await self.open(start)
        try await self.type(typed)
        #expect(self.state == end)
        #expect(self.source(url) == Self.header + "#+FILETAGS: :@home:\n" + end.replacing("|", with: ""))
        #expect(self.listed == ["@home"])
        self.window.orderOut(nil)
    }

    @Test func aChosenNameLeavesTheTextAndUndoTakesItBack() async throws {
        let url = try await self.open("Milch|\n", header: Self.header + "#+FILETAGS: :alt:\n")
        try await self.type(" @")
        try await self.press("\r", code: 36)
        #expect(self.state == "Milch |\n")
        #expect(self.source(url) == Self.header + "#+FILETAGS: :@Büro:alt:\nMilch \n")
        #expect(self.listed == ["@Büro", "alt"])
        #expect(self.window.firstResponder === self.editor.textView)
        while self.editor.noteUndoManager.canUndo == true {
            self.editor.textView.undo(nil)
        }
        #expect(self.source(url) == Self.header + "#+FILETAGS: :alt:\nMilch\n")
        #expect(self.listed == ["alt"])
        while self.editor.noteUndoManager.canRedo == true {
            self.editor.textView.redo(nil)
        }
        #expect(self.source(url) == Self.header + "#+FILETAGS: :@Büro:alt:\nMilch \n")
        self.window.orderOut(nil)
    }

    @Test func escapeCodeAndTheSourceKeepWhatWasTyped() async throws {
        let url = try await self.open("Milch|\n")
        try await self.type(" @anna")
        try await self.press("\u{1B}", code: 53)
        try await self.type(" =git #x= da")
        #expect(self.source(url) == Self.header + "Milch @anna =git #x= da\n")
        #expect(self.listed == [])
        self.editor.toggleSource()
        try await self.type(" #y z")
        #expect(self.source(url).contains("#y z") == true)
        #expect(self.source(url).contains("FILETAGS") == false)
        self.window.orderOut(nil)
    }

    @Test(arguments: [
        ("[[file:a.org][sie|he]]\n", " @anna und", "[[file:a.org][sie @anna undhe]]\n"), ("[[file:a|.org]]\n", " #b c", "[[file:a #b c.org]]\n"),
        ("Text |\n", "[[file:a.org][siehe @anna und", "Text [[file:a.org][siehe @anna und\n")
    ])
    func namesInALinkStayInIt(start: String, typed: String, end: String) async throws {
        let url = try await self.open(start)
        try await self.type(typed)
        #expect(self.source(url) == Self.header + end)
        #expect(self.listed.isEmpty == true)
        self.window.orderOut(nil)
    }

    @Test func aBlockAtTheStartIsShownAndItsTextStaysAsItIs() async throws {
        let url = try await self.open("#+begin_src c\nint x;|\n#+end_src\n")
        #expect(self.editor.textView.string == "#+begin_src c\nint x;\n#+end_src\n")
        try await self.type(" @name x")
        #expect(self.source(url) == Self.header + "#+begin_src c\nint x; @name x\n#+end_src\n")
        #expect(self.listed.isEmpty == true)
        self.window.orderOut(nil)
    }

    @Test func leavingTheTextFinishesTheName() async throws {
        let url = try await self.open("Milch|\n")
        // Moving the caret away.
        try await self.type(" #a")
        try await self.press("\u{F702}", code: 123)
        await self.editor.mentionPicker.takeTask?.value
        #expect(self.state == "Milch|\n")
        // The source, another focus, and closing the note.
        try await self.type(" #b")
        self.editor.toggleSource()
        #expect(self.editor.mentionBar.isHidden == true)
        #expect(self.editor.textView.string == Self.header + "#+FILETAGS: :a:b:\nMilch\n")
        self.editor.toggleSource()
        #expect(self.editor.mentionBar.isHidden == false)
        self.editor.textView.setSelectedRange(NSRange(location: 5, length: 0))
        try await self.type(" #c")
        self.window.makeFirstResponder(nil)
        await self.editor.mentionPicker.takeTask?.value
        #expect(self.listed == ["a", "b", "c"])
        self.window.makeFirstResponder(self.editor.textView)
        self.editor.textView.setSelectedRange(NSRange(location: 5, length: 0))
        try await self.type(" #non-vegan")
        await self.editor.show(nil).value
        #expect(try self.notes.read("a.org") == Self.header + "#+FILETAGS: :a:b:c:non_vegan:\nMilch\n")
        #expect(url.lastPathComponent == "a.org")
        #expect(self.editor.mentionBar.isHidden == true)
        self.window.orderOut(nil)
    }

    @Test func theBarListsAndRemoves() async throws {
        let url = try await self.open("* Kopf :oben:\nMilch @anna|\n", header: "#+TITLE: Notiz\n#+CATEGORY: Alt\n#+FILETAGS: :kauf:@Büro:oben:\n")
        #expect(self.listed == ["@Büro", "@Alt", "kauf", "oben"])
        #expect(self.editor.mentionBar.mentions.map(\.isRemovable) == [true, false, true, true])
        try #require(self.editor.mentionBar.chips.last).removeButton.performClick(nil)
        #expect(self.source(url).contains("#+FILETAGS: :@Büro:kauf:\n") == true)
        // The heading still has it.
        #expect(self.editor.mentionBar.mentions.last == ShownMention(mention: Mention(kind: .tag, name: "oben"), isRemovable: false))
        #expect(self.state == "* Kopf :oben:\nMilch @anna|\n")
        self.editor.noteUndoManager.undo()
        #expect(self.source(url).contains("#+FILETAGS: :@Büro:kauf:oben:\n") == true)
        // What the note already has, or never had, changes nothing.
        let revision = self.editor.revision
        self.editor.set(Mention(kind: .tag, name: "KAUF"), isOn: true)
        self.editor.set(Mention(kind: .tag, name: "weg"), isOn: false)
        #expect(self.editor.revision == revision)
        await self.editor.show(nil).value
        self.editor.set(Mention(kind: .tag, name: "x"), isOn: true)
        #expect(self.library.setMention(Mention(kind: .tag, name: "x"), isOn: true, in: url).isEmpty == true)
        self.window.orderOut(nil)
    }
}

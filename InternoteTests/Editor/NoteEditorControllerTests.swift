import AppKit
import IntertextCore
import Testing

@testable import Internote

@MainActor
struct NoteEditorControllerTests {
    static let none = NSRange(location: NSNotFound, length: 0)
    static let header = ":PROPERTIES:\n:ID:       x\n:END:\n#+TITLE: Einkauf\n\n"

    let notes: NoteFolder
    let recovery: TemporaryFolder
    let library: NotesLibrary
    let editor = NoteEditorController()
    let guardian = TextKit1Guard()

    init() throws {
        self.notes = try NoteFolder()
        self.recovery = try TemporaryFolder()
        self.library = NotesLibrary(folder: self.notes.url, configuration: .testing(recovery: self.recovery.url))
        self.editor.library = self.library
        self.library.onEvent = self.editor.handle
    }

    @discardableResult
    func open(_ source: String, path: String = "a.org") async throws -> URL {
        let url = try self.notes.write(path, source)
        await self.library.scan()
        await self.editor.show(url).value
        return url
    }

    var shown: String {
        return self.editor.textView.string
    }

    func session(_ url: URL) -> String {
        return self.library.live.session.documents[url]?.text.string ?? ""
    }

    /// Puts the caret right after `marker` in the shown text.
    func caret(after marker: String) throws {
        let range = (self.shown as NSString).range(of: marker)
        try #require(range.location != NSNotFound)
        self.editor.textView.setSelectedRange(NSRange(location: range.upperBound, length: 0))
    }

    func type(_ text: String) {
        self.editor.textView.insertText(text, replacementRange: Self.none)
    }

    func newline() {
        self.editor.textView.insertNewline(nil)
    }

    @Test func showsTheBodyAndHidesTheHeader() async throws {
        let source = Self.header + "* Liste\n- [ ] Milch\n"
        let url = try await self.open(source)
        #expect(self.shown == "* Liste\n- [ ] Milch\n")
        #expect(self.editor.bodyStart == Self.header.utf8.count)
        #expect(self.editor.failureLabel.isHidden == true)
        #expect(self.editor.textView.isEditable == true)
        #expect(self.editor.url == url)
        // After the heading's hidden stars.
        #expect(self.editor.textView.selectedRange() == NSRange(location: 2, length: 0))
        await self.editor.show(nil).value
        #expect(self.shown == "")
        #expect(self.editor.failureLabel.isHidden == true)
        #expect(self.editor.textView.isEditable == false)
        #expect(try self.notes.read("a.org") == source)
        #expect(self.guardian.fallbackCount == 0)
        #expect(NoteEditorController(coder: NSCoder()) == nil)
    }

    @Test func typingChangesTheSourceAndUndoTakesItBack() async throws {
        let url = try await self.open("Hallo\n")
        try self.caret(after: "Hallo")
        self.type(" Welt")
        #expect(self.session(url).hasPrefix(":PROPERTIES:\n:ID:") == true)
        #expect(self.session(url).hasSuffix(":END:\nHallo Welt\n") == true)
        #expect(self.shown == "Hallo Welt\n")
        #expect(self.editor.bodyStart == self.session(url).utf8.count - "Hallo Welt\n".utf8.count)
        #expect(self.editor.noteUndoManager.canUndo == true)
        self.editor.noteUndoManager.undo()
        #expect(self.shown == "Hallo\n")
        #expect(self.session(url).hasSuffix(":END:\nHallo\n") == true)
        self.editor.noteUndoManager.redo()
        #expect(self.session(url).hasSuffix(":END:\nHallo Welt\n") == true)
    }

    @Test func returnInsertsAsManyLinesAsPressedAnywhere() async throws {
        let url = try await self.open(Self.header + "Eins\nZwei\n")
        try self.caret(after: "Eins\n")
        self.newline()
        self.newline()
        self.newline()
        #expect(self.shown == "Eins\n\n\n\nZwei\n")
        #expect(self.session(url) == Self.header + "Eins\n\n\n\nZwei\n")
        #expect(self.editor.textView.selectedRange() == NSRange(location: 8, length: 0))
        self.editor.textView.setSelectedRange(NSRange(location: 0, length: 0))
        self.newline()
        #expect(self.editor.textView.selectedRange() == NSRange(location: 1, length: 0))
        self.editor.textView.setSelectedRange(NSRange(location: 0, length: 0))
        self.type("Null")
        #expect(self.session(url) == Self.header + "Null\nEins\n\n\n\nZwei\n")
        self.editor.textView.insertLineBreak(nil)
        #expect(self.session(url) == Self.header + "Null\n\nEins\n\n\n\nZwei\n")
    }

    @Test func returnContinuesListsAndEndsThemInAnEmptyItem() async throws {
        let url = try await self.open(Self.header + "- [ ] Milch\n1. eins\n  * tief\n* Kopf\n")
        try self.caret(after: "Milch")
        self.newline()
        self.type("Brot")
        #expect(self.session(url).contains("- [ ] Milch\n- [ ] Brot\n") == true)
        try self.caret(after: "eins")
        self.newline()
        #expect(self.session(url).contains("1. eins\n2. \n") == true)
        self.newline()
        #expect(self.session(url).contains("1. eins\n\n  * tief") == true)
        try self.caret(after: "tief")
        self.newline()
        #expect(self.session(url).contains("  * tief\n  * \n") == true)
        try self.caret(after: "Kopf")
        self.newline()
        #expect(self.session(url).hasSuffix("* Kopf\n\n") == true)
        let range = (self.shown as NSString).range(of: "Brot")
        self.editor.textView.setSelectedRange(range)
        #expect(self.editor.continueList() == false)
    }

    @Test func compositionsAreTextLikeAnyOther() async throws {
        let url = try await self.open("Text\n")
        try self.caret(after: "Text")
        self.editor.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: Self.none)
        #expect(self.editor.textView.hasMarkedText() == true)
        #expect(self.session(url).hasSuffix("Text´\n") == true)
        self.type("é")
        #expect(self.editor.textView.hasMarkedText() == false)
        #expect(self.session(url).hasSuffix("Texté\n") == true)
        #expect(self.shown == "Texté\n")
    }

    @Test func aHeaderWithoutAFinalNewlineGetsOneBeforeTheBody() async throws {
        let url = try await self.open("#+TITLE: Leer")
        #expect(self.shown == "")
        self.type("Hallo")
        self.type(" Welt")
        #expect(self.session(url).hasSuffix("#+TITLE: Leer\nHallo Welt") == true)
        #expect(self.shown == "Hallo Welt")
    }

    @Test func clickingACheckboxTicksItAndUndoUnticksIt() async throws {
        let url = try await self.open(Self.header + "- [ ] Milch\n")
        let link = try #require(self.editor.textView.attributedString().attribute(.link, at: 3, effectiveRange: nil) as? String)
        #expect(link == NoteStyler.checkboxLink)
        #expect(self.editor.textView(self.editor.textView, clickedOnLink: link, at: 3) == true)
        #expect(await waitUntil { self.shown == "- [X] Milch\n" })
        #expect(try self.notes.read("a.org").contains("- [X] Milch") == true)
        #expect((self.editor.textView.attributedString().attribute(.foregroundColor, at: 7, effectiveRange: nil) as? NSColor) == .secondaryLabelColor)
        self.editor.noteUndoManager.undo()
        #expect(self.shown == "- [ ] Milch\n")
        #expect(self.session(url) == Self.header + "- [ ] Milch\n")
    }

    /// AppKit leaves the caret where it was when a link is clicked: at the top of a note just opened.
    @Test func clickingACheckboxBringsTheCaretToItsItem() async throws {
        try await self.open(Self.header + "* Liste [0/3]\n- [ ] Milch\n- [ ] Brot\n- [ ]")
        let view = self.editor.textView
        #expect(view.selectedRange().location == 2)
        for (item, ticked) in [("[ ] Brot", "[1/3]"), ("[ ] Milch", "[2/3]")] {
            let box = (self.shown as NSString).range(of: item).location
            #expect(self.editor.textView(view, clickedOnLink: NoteStyler.checkboxLink, at: box) == true)
            #expect(view.selectedRange() == NSRange(location: box + 4, length: 0))
            #expect(await waitUntil { self.shown.contains(ticked) })
            #expect(view.selectedRange() == NSRange(location: box + 4, length: 0))
        }
        let last = (self.shown as NSString).length
        #expect(self.editor.textView(view, clickedOnLink: NoteStyler.checkboxLink, at: last - 3) == true)
        #expect(view.selectedRange() == NSRange(location: last, length: 0))
        #expect(await waitUntil { self.shown.contains("[3/3]") })
        #expect(view.selectedRange() == NSRange(location: last, length: 0))
    }

    /// Opens a long note in a window and scrolls down in it, a page at a time.
    func openScrolledDown(pages: Int) async throws -> NSWindow {
        let chapters = (0 ..< 40).map { "** Kapitel \($0) [/]\n- Punkt /eins/ *zwei*\n- [ ] Offen \($0)\n  - [[https://example.com/\($0)][Link]]\n\n" }
        try await self.open(Self.header + chapters.joined())
        let window = NSWindow(contentRect: NSRect(x: 50, y: 100, width: 800, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = self.editor.view
        window.orderFront(nil)
        window.displayIfNeeded()
        for _ in 0 ..< pages {
            self.editor.textView.scroll(NSPoint(x: 0, y: self.editor.textView.visibleRect.minY + 300))
            window.displayIfNeeded()
        }
        return window
    }

    /// The number of the first line on the screen, and which part of it is above the edge.
    func top(in window: NSWindow) throws -> (line: Int, part: CGFloat) {
        window.displayIfNeeded()
        let view = self.editor.textView
        let manager = try #require(view.textLayoutManager)
        let y = view.visibleRect.minY - view.textContainerOrigin.y
        let fragment = try #require(manager.textLayoutFragment(for: NSPoint(x: 0, y: y)))
        let start = manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location)
        let line = (self.shown as NSString).substring(to: start).components(separatedBy: "\n").count
        return (line, (y - fragment.layoutFragmentFrame.minY) / fragment.layoutFragmentFrame.height)
    }

    /// Restyling the note throws its layout away, and TextKit 2 estimates it lower than it is, which would scroll it up.
    @Test func clickingACheckboxKeepsTheScrollPosition() async throws {
        let window = try await self.openScrolledDown(pages: 40)
        defer { window.close() }
        let before = try self.top(in: window)
        #expect(before.line > 100)
        for item in ["Offen 39", "Offen 37"] {
            let box = (self.shown as NSString).range(of: "[ ] " + item).location
            #expect(self.editor.textView(self.editor.textView, clickedOnLink: NoteStyler.checkboxLink, at: box) == true)
            #expect(await waitUntil { self.shown.contains("[X] " + item) })
            let after = try self.top(in: window)
            #expect(after.line == before.line)
            #expect(abs(after.part - before.part) < 0.05)
        }
    }

    /// The same goes for another look and another width. Everything gets larger or stays as it is, so the end of the note is no limit.
    @Test(arguments: [8, 40])
    func otherSettingsAndWidthsKeepTheScrollPosition(pages: Int) async throws {
        let window = try await self.openScrolledDown(pages: pages)
        defer { window.close() }
        var settings = TypographySettings.standard
        var source = SourceSettings(fontFamily: SourceSettings.systemMono)
        source.textSize = .large
        let changes: [(String, () -> Void)] = [
            ("bullets", { settings.bullets = .dash }), ("text size", { settings.textSize = .large }), ("line length", { settings.lineLength = .full }),
            ("wider", { window.setContentSize(NSSize(width: 950, height: 500)) }), ("narrower", { window.setContentSize(NSSize(width: 600, height: 500)) })
        ]
        for (name, change) in changes {
            let before = try self.top(in: window)
            change()
            self.editor.apply(settings)
            let after = try self.top(in: window)
            #expect(after.line == before.line, "\(name)")
            #expect(abs(after.part - before.part) < 0.05, "\(name)")
        }
        self.editor.toggleSource()
        self.editor.textView.scroll(NSPoint(x: 0, y: 1_000))
        let before = try self.top(in: window)
        self.editor.apply(source: source)
        #expect(try self.top(in: window).line == before.line)
    }

    /// The counter above the caret and the checkbox below it change at once, as with every tick.
    @Test func aTickElsewhereKeepsTheSelection() async throws {
        let url = try await self.open(Self.header + "* Liste [/]\n- [ ] Milch\n- [ ] Brot\n- [ ] Eier\n")
        let view = self.editor.textView
        view.setSelectedRange((self.shown as NSString).range(of: "Brot"))
        let offset = try #require(self.session(url).range(of: "[ ] Eier")).lowerBound
        try await self.library.toggleCheckbox(in: url, at: self.session(url).utf8.distance(from: self.session(url).startIndex, to: offset))
        #expect(await waitUntil { self.shown.contains("[1/3]") })
        #expect((self.shown as NSString).substring(with: view.selectedRange()) == "Brot")
    }

    /// A drawer the text shows, since it isn't on the first line or was just pasted, gets the ID; later edits still land where they are made.
    @Test(arguments: ["\n:PROPERTIES:\n:X: y\n:END:\nText\n", "Text\n"])
    func anIDInTheVisibleTextMovesNothingElse(source: String) async throws {
        let url = try await self.open(source)
        if source.hasPrefix("Text") == true {
            self.editor.textView.insertText(":PROPERTIES:\n:X: y\n:END:\n", replacementRange: NSRange(location: 0, length: 0))
        }
        else {
            try self.caret(after: "Text")
            self.type("!")
        }
        #expect(await waitUntil { self.session(url).contains(":ID: ") == true && self.editor.revision == self.library.live.session.documents[url]?.revision })
        for _ in 0 ..< 5 {
            await Task.yield()
        }
        let whole = self.session(url)
        #expect(whole.hasSuffix(self.shown) == true)
        #expect(self.editor.bodyStart == whole.utf8.count - self.shown.utf8.count)
        self.editor.textView.insertText("# x\n", replacementRange: NSRange(location: 0, length: 0))
        #expect(self.session(url).contains("# x\n") == true)
        #expect(self.session(url).hasSuffix(self.shown) == true)
        #expect(self.session(url).replacing("# x\n", with: "", maxReplacements: 1) == whole)
    }

    @Test func aNoteThatCannotBeReadSaysWhyAndOpensLater() async throws {
        let url = try self.notes.write("b.org", "Zweite\n")
        try self.notes.setPermissions(0, of: "b.org")
        await self.editor.show(url).value
        #expect(self.editor.url == nil)
        // Nothing to come back to at the next launch.
        #expect(self.editor.requestedURL == nil)
        #expect(self.editor.failureLabel.isHidden == false)
        #expect(self.editor.failureLabel.stringValue.hasPrefix("Internote couldn't open “b.org”.") == true)
        try self.notes.setPermissions(0o644, of: "b.org")
        await self.editor.show(url).value
        #expect(self.shown == "Zweite\n")
        await self.editor.show(self.notes.url("missing.org")).value
        #expect(self.editor.failureLabel.stringValue.hasSuffix("Its file no longer exists.") == true)
        // A failure that comes after the next choice changes nothing about it.
        self.editor.show(self.notes.url("missing.org"))
        await self.editor.show(url).value
        #expect(self.editor.requestedURL == url)
        await self.editor.show(nil).value
        #expect(self.editor.failureLabel.isHidden == true)
    }

    @Test(arguments: [
        ("9.", "10."), ("9223372036854775806)", "9223372036854775807)"), ("9223372036854775807.", "9223372036854775807."), ("99999999999999999999.", "99999999999999999999.")
    ])
    func aListCountsAsFarAsItCan(marker: String, next: String) async throws {
        _ = try await self.open(Self.header + "\(marker) eins\n")
        try self.caret(after: "eins")
        #expect(self.editor.continueList() == true)
        #expect(self.shown == "\(marker) eins\n\(next) \n")
    }

    @Test func changesFromDiskAndConflictsReachThePane() async throws {
        let url = try await self.open("Alt\n")
        try self.notes.write("a.org", "Alt\nNeu\n")
        await self.library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(self.shown == "Alt\nNeu\n")
        try self.notes.write("a.org", "Neu\n")
        await self.library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(self.shown == "Neu\n")
        try self.caret(after: "Neu")
        self.type("!")
        try self.notes.write("a.org", "Von Emacs\n")
        await self.library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(self.editor.banner.isHidden == false)
        self.editor.banner.onResolve(false)
        #expect(await waitUntil { self.shown == "Von Emacs\n" && self.editor.banner.isHidden == true })
        try self.caret(after: "Emacs")
        self.type("?")
        try self.notes.write("a.org", "Wieder\n")
        await self.library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        self.editor.banner.onResolve(true)
        #expect(await waitUntil { (try? self.notes.read("a.org"))?.contains("Von Emacs?") == true })
        #expect(self.shown == "Von Emacs?\n")
    }

    /// The bar goes once there is nothing left to choose: with the next save, or when the file changes again before it.
    @Test(arguments: [true, false])
    func takingEditsBackDuringAConflictShowsTheFile(isSaved: Bool) async throws {
        let url = try await self.open(":PROPERTIES:\n:ID: x\n:END:\nAlt\n")
        self.library.onEvent = { event in
            self.editor.handle(event)
        }
        try self.caret(after: "Alt")
        self.type("!")
        try self.notes.write("a.org", ":PROPERTIES:\n:ID: x\n:END:\nNeu\n")
        await self.library.handle([FileWatcher.Event(url: url, needsRescan: false)])
        #expect(self.editor.banner.isHidden == false)
        self.editor.noteUndoManager.undo()
        #expect(self.shown == "Alt\n")
        if isSaved == true {
            await self.library.save(url)
            #expect(self.shown == "Neu\n")
        }
        else {
            try self.notes.write("a.org", ":PROPERTIES:\n:ID: x\n:END:\nNeuer\n")
            await self.library.handle([FileWatcher.Event(url: url, needsRescan: false)])
            #expect(self.shown == "Neuer\n")
        }
        #expect(self.editor.banner.isHidden == true)
    }

    /// The text view has to have the very bytes of the source, or the places of later edits are wrong.
    @Test func anotherSpellingReachesTheText() async throws {
        let header = ":PROPERTIES:\n:ID: x\n:END:\n"
        let url = try await self.open(header + "\u{E9}a\u{301} x\n")
        _ = self.library.replace(header.utf8.count ..< header.utf8.count + 5, with: "e\u{301}\u{E1}", in: url)
        self.editor.set(Mention(kind: .tag, name: "neu"), isOn: true)
        #expect(self.shown.isIdentical(to: "e\u{301}\u{E1} x\n") == true)
        self.editor.textView.insertText("!", replacementRange: NSRange(location: 2, length: 0))
        let source = try #require(self.library.live.session.documents[url]?.text.string)
        #expect(source.isIdentical(to: header + "#+FILETAGS: :neu:\ne\u{301}!\u{E1} x\n") == true)
    }

    /// The undo history of the note doesn't fit once its source was spelled differently.
    @Test func anUndoHistoryNeedsTheSameBytes() async throws {
        let header = ":PROPERTIES:\n:ID: x\n:END:\n"
        let url = try await self.open(header + "\u{E9}a\u{301}\n")
        let history = self.editor.noteUndoManager
        self.editor.toggleSource()
        self.editor.toggleSource()
        #expect(self.editor.noteUndoManager === history)
        self.editor.toggleSource()
        _ = self.library.replace(header.utf8.count ..< header.utf8.count + 5, with: "e\u{301}\u{E1}", in: url)
        self.editor.followSource()
        self.editor.toggleSource()
        #expect(self.editor.noteUndoManager !== history)
    }

    /// A header without a final line ending gets one before the first text; any ending is one.
    @Test(arguments: [("#+TITLE: T", "#+TITLE: T\nx"), ("#+TITLE: T\n", "#+TITLE: T\nx"), ("#+TITLE: T\r", "#+TITLE: T\rx"), ("#+TITLE: T\r\n", "#+TITLE: T\r\nx")])
    func theFirstTextStartsItsOwnLine(source: String, expected: String) async throws {
        let url = try await self.open(source)
        self.editor.textView.insertText("x", replacementRange: NSRange(location: 0, length: 0))
        #expect(self.library.live.session.documents[url]?.text.string.hasSuffix(expected) == true)
        #expect(self.shown == "x")
    }

    @Test func aFailedSaveShowsInThePaneUntilItWorks() async throws {
        let url = try await self.open("Alt\n")
        self.library.onEvent = { event in
            self.editor.handle(event)
        }
        try self.caret(after: "Alt")
        self.type("!")
        try self.notes.setPermissions(0o555)
        await self.library.save(url)
        #expect(self.editor.banner.isHidden == false)
        #expect(self.editor.banner.retryButton.isHidden == false)
        try self.notes.setPermissions(0o755)
        self.editor.banner.retryButton.performClick(nil)
        #expect(await waitUntil { self.editor.banner.isHidden == true })
        #expect(try self.notes.read("a.org").contains("Alt!") == true)
    }

    @Test func whatIsTypedBeforeTheTextFollowedStays() async throws {
        let url = try await self.open("Eins\n")
        let view = try #require(self.editor.sessionView)
        _ = try self.library.perform(.move(.documentEnd, extending: false), in: view)
        _ = try self.library.perform(.type("A"), in: view)
        try self.caret(after: "Eins")
        self.type("x")
        #expect(await waitUntil { self.shown == "Einsx\nA" })
        #expect(self.session(url).hasSuffix("Einsx\nA") == true)
        #expect(self.editor.textView.selectedRange() == NSRange(location: 5, length: 0))
        self.editor.handle(.indexed(url))
        self.editor.handle(.removed(URL(filePath: "/elsewhere.org")))
        #expect(self.shown == "Einsx\nA")
    }

    /// The header changes from the sidebar while the user types: both stay, and typing is one step to undo.
    @Test func typingAndAChangeOfTheHeaderBothStay() async throws {
        let url = try await self.open(Self.header + "Text\n")
        try self.caret(after: "Text")
        let home = Mention(kind: .context, name: "Home")
        _ = self.library.setMention(home, isOn: true, in: url)
        self.type("e")
        self.type(" mehr")
        #expect(self.session(url).hasSuffix("Texte mehr\n") == true)
        #expect(self.session(url).contains(":@Home:") == true)
        #expect(await waitUntil { self.editor.mentionBar.chips.isEmpty == false })
        #expect(self.shown == "Texte mehr\n")
        self.editor.noteUndoManager.undo()
        #expect(self.shown == "Text\n")
        #expect(self.session(url).contains(":@Home:") == true)
        #expect(self.session(url).hasSuffix("Text\n") == true)
    }

    /// The change shows at once, not only when it is on disk.
    @Test func aChangeFromTheSidebarShowsBeforeItIsSaved() async throws {
        let url = try await self.open(Self.header + "Text\n")
        var isShown: [Bool] = []
        self.library.onEvent = { event in
            self.editor.handle(event)
            isShown.append(self.editor.mentionBar.chips.isEmpty == false)
        }
        try await self.library.setTrashed(true, in: url)
        #expect(isShown.first == true)
        #expect(try self.notes.read("a.org").contains("@Trash") == true)
    }

    /// Both changed the same words, so what was typed goes behind, and the user is told.
    @Test(arguments: [("x", "Zweix\n", true), ("", "Zwei\n", true)])
    func whatIsTypedIntoAChangedPassageStays(typed: String, expected: String, isNoticed: Bool) async throws {
        let url = try await self.open(Self.header + "Eins\n")
        let start = Self.header.utf8.count
        _ = self.library.replace(start ..< start + 4, with: "Zwei", in: url)
        self.editor.textView.insertText(typed, replacementRange: NSRange(location: 1, length: 2))
        #expect(self.session(url) == Self.header + expected)
        #expect((self.editor.notice.isHidden == false) == isNoticed)
        #expect(await waitUntil { self.shown == expected })
    }

    /// The first edit in the source brings an ID, which the text gets a moment later. An input method can change the text again before that.
    @Test(arguments: ["Text\n", "\n:PROPERTIES:\n:X: y\n:END:\nText\n"])
    func severalEditsAtOnceFindTheirPlaces(source: String) async throws {
        let url = try await self.open(source)
        self.editor.toggleSource()
        let end = (source as NSString).range(of: "Text").upperBound
        self.editor.textView.insertText("a", replacementRange: NSRange(location: end, length: 0))
        self.editor.textView.insertText("bc", replacementRange: NSRange(location: end, length: 1))
        self.editor.textView.insertText("<", replacementRange: NSRange(location: end - 4, length: 0))
        #expect(await waitUntil { self.shown == self.session(url) })
        let text = self.session(url)
        #expect(text.hasSuffix("<Textbc\n") == true)
        #expect(text.components(separatedBy: ":ID:").count == 2)
        #expect(text.components(separatedBy: ":PROPERTIES:").count == 2)
        await self.library.save(url)
        #expect(try self.notes.read("a.org") == text)
    }

    @Test func commandPeriodShowsTheWholeSourceWhereTheTitleCanChange() async throws {
        let url = try await self.open(Self.header + "Text\n")
        try self.caret(after: "Te")
        self.editor.toggleSource()
        #expect(self.editor.isShowingSource == true)
        #expect(self.shown == Self.header + "Text\n")
        #expect(self.editor.bodyStart == 0)
        #expect(self.editor.textView.selectedRange() == NSRange(location: Self.header.utf16.count + 2, length: 0))
        let font = self.editor.textView.attributedString().attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(font?.isFixedPitch == true)
        let title = (self.shown as NSString).range(of: "Einkauf")
        self.editor.textView.setSelectedRange(NSRange(location: title.upperBound, length: 0))
        self.type("sliste")
        #expect(self.session(url).contains("#+TITLE: Einkaufsliste\n") == true)
        #expect(self.editor.noteTitle == "Einkaufsliste")
        self.editor.toggleSource()
        #expect(self.editor.isShowingSource == false)
        #expect(self.shown == "Text\n")
        // A caret in the hidden header lands at the start of the body.
        #expect(self.editor.textView.selectedRange() == NSRange(location: 0, length: 0))
        self.editor.toggleSource()
        self.editor.textView.setSelectedRange(NSRange(location: (self.shown as NSString).length, length: 0))
        self.editor.toggleSource()
        #expect(self.editor.textView.selectedRange() == NSRange(location: 5, length: 0))
    }

    @Test func theFirstEditOfANoteShowsItsNewIDInTheSource() async throws {
        let url = try await self.open("#+TITLE: Neu\n\nText\n")
        self.editor.toggleSource()
        self.editor.textView.setSelectedRange(NSRange(location: 12, length: 0))
        self.type("e")
        #expect(self.session(url).hasPrefix(":PROPERTIES:\n:ID:") == true)
        #expect(await waitUntil { self.shown == self.session(url) })
        #expect(self.shown.contains("#+TITLE: Neue\n") == true)
    }

    @Test func sourceSettingsRestyleTheSourceOnly() async throws {
        try await self.open("Text\n")
        let settings = SourceSettings(fontFamily: "Menlo", textSize: .large, lineSpacing: .loose)
        self.editor.apply(source: settings)
        let normal = self.editor.textView.attributedString().attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(normal?.familyName != "Menlo")
        self.editor.toggleSource()
        let source = self.editor.textView.attributedString().attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(source?.familyName == "Menlo")
        self.editor.apply(source: SourceSettings(fontFamily: "Menlo", textSize: .small))
        let smaller = self.editor.textView.attributedString().attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect((smaller?.pointSize ?? 0) < (source?.pointSize ?? 0))
        await self.editor.show(nil).value
        #expect(self.editor.isShowingSource == false)
        self.editor.toggleSource()
        #expect(self.editor.isShowingSource == false)
    }

    @Test func markersStayHiddenAtTheCaretAndShowInTheSource() async throws {
        let url = try await self.open("Eins /zwei/\n\nDrei /vier/\n")
        func isVisible(_ marker: String) -> Bool {
            let location = (self.shown as NSString).range(of: marker).location
            return self.editor.textView.attributedString().attribute(.foregroundColor, at: location, effectiveRange: nil) as? NSColor != .clear
        }
        try self.caret(after: "zw")
        #expect(isVisible("/zwei") == false)
        self.type("x")
        #expect(isVisible("/zwxei") == false)
        #expect(self.session(url).hasSuffix("Eins /zwxei/\n\nDrei /vier/\n") == true)
        // A composition goes through the restyling too.
        try self.caret(after: "vier/")
        self.editor.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: Self.none)
        self.editor.textView.setMarkedText("´´", selectedRange: NSRange(location: 2, length: 0), replacementRange: Self.none)
        self.type("é")
        #expect(self.session(url).hasSuffix("Drei /vieré/\n") == true)
        #expect(isVisible("/vier") == false)
        self.editor.toggleSource()
        #expect(isVisible("/zwxei") == true)
    }

    @Test func differencesKeepSurrogatePairsWhole() {
        let same = TextDifference.between("abc", and: "abc")
        #expect(same.range == NSRange(location: 3, length: 0))
        #expect(same.replacement == "")
        let middle = TextDifference.between("a😀b", and: "a😃b")
        #expect(middle.range == NSRange(location: 1, length: 2))
        #expect(middle.replacement == "😃")
        let lead = TextDifference.between("😀", and: "🈀")
        #expect(lead.range == NSRange(location: 0, length: 2))
        #expect(lead.replacement == "🈀")
        let grown = TextDifference.between("ab", and: "axb")
        #expect(grown.range == NSRange(location: 1, length: 0))
        #expect(grown.replacement == "x")
    }

    /// `|` is the place.
    @Test(arguments: [
        ("a|bc", "abxc", "a|bxc"), ("ab|c", "xabc", "xab|c"), ("[/]\na|b\n[ ]", "[1/2]\nab\n[X]", "[1/2]\na|b\n[X]"),
        ("[/]\nab\n[ |]", "[1/2]\nab\n[X]", "[1/2]\nab\n[X|]"), ("a\nb|\nc", "x\ny", "x\ny|"), ("a12|3b", "axyb", "axy|b")
    ])
    func placesKeepTheirLines(old: String, new: String, expected: String) {
        let place = (old as NSString).range(of: "|").location
        let found = TextDifference.place(of: place, from: old.replacingOccurrences(of: "|", with: "") as NSString, to: new as NSString)
        #expect(found == (expected as NSString).range(of: "|").location)
    }

    @Test func theTitleLinesUpWithTheColumnAndTheSourceIsAsWideAsTheWindow() async throws {
        try await self.open("Text\n")
        self.editor.view.frame = NSRect(x: 0, y: 0, width: 1_200, height: 500)
        self.editor.view.layoutSubtreeIfNeeded()
        let column = try #require(self.editor.textView.columnWidth)
        let start = self.editor.textView.textContainerInset.width + 5
        #expect(abs(start - (self.editor.textView.frame.width - column) / 2) < 0.01)
        #expect(self.editor.header.inset == start)
        #expect(self.editor.titleView.textView.frame.minX == start)
        var settings = TypographySettings()
        settings.lineLength = .full
        // The text isn't styled anew for that.
        self.editor.textView.textStorage?.addAttribute(.font, value: NSFont.systemFont(ofSize: 9), range: NSRange(location: 0, length: 4))
        self.editor.apply(settings)
        #expect(self.editor.header.inset == 29)
        #expect((self.editor.textView.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == 9)
        self.editor.apply(.standard)
        self.editor.toggleSource()
        #expect(self.editor.textView.columnWidth == nil)
        self.editor.toggleSource()
        #expect(self.editor.textView.columnWidth == column)
    }

    @Test func blankLinesBesideAHeadingChangeItsSpaceAsTheyAreTyped() async throws {
        try await self.open(Self.header + "Text\n* Kopf\nMehr\n")
        func space() throws -> [CGFloat] {
            let location = (self.shown as NSString).range(of: "* Kopf").location
            let style = try #require(self.editor.textView.textStorage?.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle)
            return [style.paragraphSpacingBefore, style.paragraphSpacing]
        }
        let before = try space()
        try self.caret(after: "Text")
        self.newline()
        #expect(try space()[0] < before[0] - 20)
        self.editor.textView.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
        #expect(try space() == before)
        try self.caret(after: "Kopf")
        self.newline()
        #expect(try space()[1] == 0)
        self.editor.noteUndoManager.undo()
        #expect(try space() == before)
    }

    @Test func typographyChangesRestyleTheNote() async throws {
        try await self.open("Text\n")
        var settings = TypographySettings()
        settings.textSize = .extraLarge
        self.editor.apply(settings)
        let font = self.editor.textView.attributedString().attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(abs((font?.pointSize ?? 0) - 15 * 1.3) < 0.001)
    }

    @Test func linksOpenThroughTheOwner() async throws {
        var opened: [String] = []
        self.editor.onOpenLink = { opened.append($0) }
        #expect(self.editor.textView(self.editor.textView, clickedOnLink: "id:abc", at: 0) == true)
        _ = self.editor.textView(self.editor.textView, clickedOnLink: URL(string: "https://example.com") as Any, at: 0)
        _ = self.editor.textView(self.editor.textView, clickedOnLink: 7, at: 0)
        #expect(opened == ["id:abc", "https://example.com", ""])
    }

    @Test func askingForTheShownNoteAgainKeepsItOpen() async throws {
        let url = try await self.open("Eins\n")
        let view = self.editor.sessionView
        try self.caret(after: "Eins")
        self.type("!")
        await self.editor.show(url).value
        // The words above the text are counted only once the typing stops.
        self.editor.header.propertiesDisplay[.size] = .both
        await self.editor.show(url.appending(path: "../a.org")).value
        #expect(self.editor.sessionView == view)
        #expect(self.editor.noteUndoManager.canUndo == true)
        #expect(self.editor.undoManager(for: self.editor.textView) === self.editor.noteUndoManager)
    }

    @Test func transclusionsShowTheirSourceLine() async throws {
        try await self.open("Vorher\n#+TRANSCLUDE: [[id:x]]\n")
        #expect(self.shown == "Vorher\n#+TRANSCLUDE: [[id:x]]\n")
        let editor = NoteEditorController(transclusions: { _ in [.paragraph(Paragraph(inlines: [.text("geliehen")]))] })
        editor.library = self.library
        await editor.show(self.notes.url("a.org")).value
        #expect(editor.textView.string == "Vorher\n#+TRANSCLUDE: [[id:x]]\n")
    }

    @Test func missingNotesDontOpen() async {
        await self.editor.show(self.notes.url("missing.org")).value
        #expect(self.editor.url == nil)
        #expect(self.editor.failureLabel.isHidden == false)
    }

    @Test func nothingHappensWithoutANote() throws {
        let editor = NoteEditorController()
        _ = editor.view
        editor.toggleCheckbox(at: 0)
        editor.banner.onResolve(true)
        editor.apply(TypographySettings(textSize: .large))
        editor.followSource()
        let storage = try #require(editor.textView.textStorage)
        editor.textStorage(storage, didProcessEditing: .editedCharacters, range: NSRange(location: 0, length: 0), changeInLength: 0)
        editor.textStorage(storage, didProcessEditing: .editedAttributes, range: NSRange(location: 0, length: 0), changeInLength: 0)
        #expect(editor.continueList() == false)
        #expect(editor.textView.string == "")
    }

    @Test func aKeystrokeInAHundredKilobyteNoteTakesUnderAFrame() async throws {
        let paragraph = "Ein Absatz mit genug Text, um die Zeile zu füllen, und noch etwas mehr dazu.\n\n"
        let source = Self.header + String(repeating: paragraph, count: 100 * 1_024 / paragraph.utf8.count)
        try await self.open(source)
        self.editor.textView.setSelectedRange(NSRange(location: self.shown.utf16.count / 2, length: 0))
        self.type("a")
        // The fastest of many, since other tests and programs run at the same time, on a CI runner for longer than a few keystrokes take.
        let durations = (0 ..< 50).map { _ in ContinuousClock().measure { self.type("b") } }
        let fastest = try #require(durations.min())
        #expect(fastest < .milliseconds(16))
    }
}

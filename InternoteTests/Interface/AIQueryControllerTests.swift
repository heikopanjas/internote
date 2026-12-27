import AppKit
import Testing

@testable import Internote

@MainActor
struct AIQueryControllerTests {
    static let note = URL(filePath: "/notes/list.org")
    static let home = Mention(kind: .context, name: "Home_Office")

    let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
    let button = NSView(frame: NSRect(x: 147, y: 660, width: 28, height: 28))
    let controller = AIQueryController()
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.panjas.internote.tests.ai.\(UUID().uuidString)"))
    let model = Model()

    /// Answers with what the test sends, and remembers what it was asked.
    @MainActor
    final class Model {
        var queries: [AIQuery] = []
        var pieces: [String] = []
        var error: AIError?
        /// Waits after the pieces until it is cancelled.
        var isEndless = false
        var spoken: [String] = []
        var inserted: [String] = []
        var saved: [String] = []
        var opened: [String] = []
    }

    init() {
        self.window.isReleasedWhenClosed = false
        self.window.contentView?.addSubview(self.button)
        let model = self.model
        self.controller.pasteboard = self.pasteboard
        self.controller.updateDelay = .zero
        self.controller.announce = { model.spoken.append($0) }
        self.controller.currentSource = { .note(Self.note) }
        self.controller.title = { _ in "Einkauf" }
        self.controller.canInsert = { true }
        self.controller.onInsert = { model.inserted.append($0) }
        self.controller.onOpenLink = { model.opened.append($0) }
        self.controller.onSave = { text in
            model.saved.append(text)
            return text != "unsaved"
        }
        self.controller.mentionPicker.suggestions = { MentionSuggestions(contexts: ["Home_Office", "Work"], tags: ["food"]) }
        self.controller.collect = { sources in
            return AIAttachments(notes: sources.map { AIAttachment(title: "\($0)", text: "12345") })
        }
        self.controller.answer = { query, onText async throws(AIError) in
            model.queries.append(query)
            for piece in model.pieces {
                onText(piece)
                await Task.yield()
            }
            if model.isEndless == true {
                try? await Task.sleep(for: .seconds(30))
                throw .stopped
            }
            if let error = model.error {
                throw error
            }
        }
    }

    func open() async {
        self.controller.show(over: self.window, under: self.button)
        await self.controller.collectTask?.value
    }

    func type(_ text: String) async {
        for character in text {
            self.controller.panel.editor.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
            await self.controller.mentionPicker.waitForNames()
        }
        await self.controller.collectTask?.value
    }

    func press(_ command: Selector) async {
        self.controller.panel.editor.doCommand(by: command)
        await self.controller.collectTask?.value
    }

    func ask(_ message: String = "Was fehlt?") async {
        self.controller.panel.field.selectText(nil)
        await self.type(message)
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
    }

    var view: AIQueryView {
        return self.controller.view
    }

    var chips: [String] {
        return self.view.chipBar.chips.map(\.label.stringValue)
    }

    @Test func theOpenNoteGoesAlongAndThePopupSaysSo() async {
        self.controller.choice = { ModelChoice(provider: .openAI, model: "gpt-x", effort: .low) }
        await self.open()
        defer { self.controller.close() }
        #expect(self.controller.isShown == true)
        #expect(self.chips == ["Einkauf"])
        #expect(self.view.summaryLabel.stringValue == "Your message goes to OpenAI, gpt-x, with 1 note of 5 characters.")
        #expect(self.view.leftOutLabel.isHidden == true)
        #expect(self.view.answerScroll.isHidden == true)
        #expect(self.view.stopButton.isHidden == true)
        #expect(self.controller.panel.contentHeight > 60)
        self.model.pieces = ["Nichts."]
        await self.ask()
        #expect(
            self.model.queries == [
                AIQuery(
                    message: "Was fehlt?", attachments: [AIAttachment(title: "note(file:///notes/list.org)", text: "12345")],
                    choice: ModelChoice(provider: .openAI, model: "gpt-x", effort: .low))
            ])
        #expect(self.controller.text == "Nichts.")
        #expect(self.view.answerView.string == "Nichts.")
        #expect(self.view.stateLabel.stringValue == "The answer is complete.")
        #expect(self.model.spoken == ["The answer is complete."])
    }

    @Test func contextsAndTagsAreAttachedByName() async {
        await self.open()
        defer { self.controller.close() }
        await self.type("Was @h")
        #expect(self.controller.mentionPicker.rows == [.existing("Home_Office")])
        // Return takes the name; it sends nothing.
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.controller.panel.field.stringValue == "Was ")
        #expect(self.controller.sources == [.note(Self.note), .mention(Self.home)])
        #expect(self.chips == ["Einkauf", "Home Office"])
        #expect(self.view.summaryLabel.stringValue.hasSuffix("with 2 notes of 10 characters together.") == true)
        #expect(self.model.queries.isEmpty == true)
        // Once is enough, and a name no note has stays in the message.
        await self.type("@home")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.controller.sources.count == 2)
        await self.type("#new ")
        #expect(self.controller.panel.field.stringValue == "Was #new ")
        self.view.chipBar.chips[0].removeButton.performClick(nil)
        await self.controller.collectTask?.value
        #expect(self.chips == ["Home Office"])
        self.view.chipBar.chips[0].removeButton.performClick(nil)
        await self.controller.collectTask?.value
        #expect(self.view.summaryLabel.stringValue == "Your message goes to Claude, claude-sonnet-5-6, without any note.")
    }

    @Test func aContextStaysWhileTheNoteFollows() async {
        await self.open()
        await self.type("@h")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        self.controller.close()
        self.controller.currentSource = { .selection("Milch", in: Self.note) }
        await self.open()
        #expect(self.chips == ["Selection in “Einkauf”", "Home Office"])
        self.controller.close()
        self.controller.currentSource = { nil }
        await self.open()
        #expect(self.chips == ["Home Office"])
        self.controller.panel.performClose(nil)
        #expect(self.controller.isShown == false)
    }

    @Test func whatWasLeftOutIsNamed() async {
        self.controller.collect = { _ in AIAttachments(notes: [], leftOut: ["A", "B"]) }
        await self.open()
        #expect(self.view.leftOutLabel.isHidden == false)
        #expect(self.view.leftOutLabel.stringValue == "Left out: “A”, “B”.")
        self.controller.close()
        self.controller.collect = { _ in AIAttachments(notes: [], leftOut: ["A", "B", "C", "D", "E"]) }
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.leftOutLabel.stringValue == "Left out: “A”, “B”, “C”, and 2 more.")
        #expect(self.view.leftOutLabel.toolTip == "A\nB\nC\nD\nE")
    }

    /// Return can come before the notes are found: then the user hasn't seen what goes along.
    @Test func nothingIsSentBeforeItWasShown() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        self.controller.collect = { _ in
            for await _ in gate {}
            return AIAttachments()
        }
        self.controller.show(over: self.window, under: self.button)
        defer { self.controller.close() }
        self.controller.panel.editor.insertText("Hallo", replacementRange: NSRange(location: NSNotFound, length: 0))
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(self.view.summaryLabel.stringValue == "Gathering the notes…")
        #expect(self.controller.answerTask == nil)
        open.finish()
        await self.controller.collectTask?.value
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
        #expect(self.model.queries.map(\.message) == ["Hallo"])
        // Nor is an empty message.
        await self.ask(" ")
        #expect(self.model.queries.count == 1)
    }

    @Test func onlyTheLatestAttachmentsCount() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        self.controller.collect = { sources in
            if sources.count == 1 {
                for await _ in gate {}
            }
            return AIAttachments(leftOut: ["\(sources.count)"])
        }
        self.controller.show(over: self.window, under: self.button)
        defer { self.controller.close() }
        let first = self.controller.collectTask
        self.controller.mentionPicker.onTake(Self.home)
        await self.controller.collectTask?.value
        open.finish()
        await first?.value
        #expect(self.controller.attachments?.leftOut == ["2"])
    }

    @Test func theAnswerArrivesStyledAndCanBeStopped() async {
        self.model.pieces = ["* Li", "ste\n", "- [ ] Milch"]
        self.model.isEndless = true
        await self.open()
        defer { self.controller.close() }
        self.controller.panel.field.stringValue = "Was fehlt?"
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.view.stateLabel.stringValue == "Thinking…")
        #expect(self.view.stopButton.isHidden == false)
        #expect(await waitUntil { self.view.answerView.string == "* Liste\n- [ ] Milch" } == true)
        #expect(self.view.stateLabel.stringValue == "Writing…")
        #expect(self.view.answerView.textStorage?.attribute(NoteStyler.hiddenMarkerAttribute, at: 0, effectiveRange: nil) != nil)
        #expect([self.view.copyButton, self.view.insertButton, self.view.saveButton].map(\.isHidden) == [true, true, true])
        // No second question meanwhile, and nothing can be done with half an answer.
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.model.queries.count == 1)
        self.controller.copyAnswer(nil)
        self.controller.insert(nil)
        self.controller.saveAnswer(nil)
        #expect(self.model.inserted.isEmpty == true)
        #expect(self.pasteboard.string(forType: .string) == nil)
        // Escape stops it first and closes the popup then.
        await self.press(#selector(NSResponder.cancelOperation(_:)))
        await self.controller.answerTask?.value
        #expect(self.controller.isShown == true)
        #expect(self.view.stateLabel.stringValue == "Stopped. The answer from Claude isn't complete.")
        #expect(self.view.answerView.string == "* Liste\n- [ ] Milch")
        #expect(self.view.copyButton.isHidden == false)
        await self.press(#selector(NSResponder.cancelOperation(_:)))
        #expect(self.controller.isShown == false)
    }

    @Test func anAnswerGoesOnWhileThePopupIsClosed() async {
        self.model.pieces = ["Ja"]
        await self.open()
        self.controller.panel.field.stringValue = "?"
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        self.controller.close()
        await self.controller.answerTask?.value
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.answerView.string == "Ja")
        #expect(self.controller.panel.field.stringValue == "?")
        // Another question replaces it.
        self.model.pieces = ["Nein"]
        await self.ask("!")
        #expect(self.view.answerView.string == "Nein")
    }

    @Test func aFailureSaysWhy() async {
        self.model.error = .usageLimitReached
        await self.open()
        defer { self.controller.close() }
        await self.ask()
        #expect(self.view.stateLabel.stringValue == "Your Claude credit or spending limit is used up.")
        #expect(self.view.stateLabel.textColor == .systemRed)
        #expect(self.view.answerScroll.isHidden == true)
        #expect(self.view.copyButton.isHidden == true)
    }

    @Test func anAnswerIsCopiedInsertedOrSaved() async throws {
        self.model.pieces = ["\n* Liste\n", "- Milch\n"]
        await self.open()
        await self.ask()
        self.view.copyButton.performClick(nil)
        #expect(self.pasteboard.string(forType: .string) == "* Liste\n- Milch")
        #expect(self.controller.isShown == true)
        self.controller.panel.onCommandReturn()
        #expect(self.model.inserted == ["* Liste\n- Milch"])
        #expect(self.controller.isShown == false)
        await self.open()
        self.view.saveButton.performClick(nil)
        await self.controller.saveTask?.value
        #expect(self.model.saved == ["* Liste\n- Milch"])
        #expect(self.controller.isShown == false)
        #expect(self.view.saveButton.keyEquivalent == "n")
        #expect(self.view.copyButton.keyEquivalentModifierMask == [.command, .shift])
        self.pasteboard.releaseGlobally()
    }

    @Test func whatCantBeSavedOrInsertedStays() async {
        self.controller.canInsert = { false }
        self.model.pieces = ["unsaved"]
        await self.open()
        defer { self.controller.close() }
        await self.ask()
        #expect(self.view.insertButton.isEnabled == false)
        self.controller.insert(nil)
        #expect(self.model.inserted.isEmpty == true)
        self.controller.saveAnswer(nil)
        await self.controller.saveTask?.value
        #expect(self.controller.isShown == true)
        #expect(self.view.stateLabel.stringValue == "Internote couldn't save the answer as a note.")
        #expect(self.view.answerView.string == "unsaved")
    }

    @Test func withoutAKeySettingsOpenInstead() async {
        var missing = 0
        self.controller.hasKey = { $0 == .openAI }
        self.controller.onMissingKey = { missing += 1 }
        await self.open()
        #expect(self.controller.isShown == false)
        #expect(missing == 1)
    }

    @Test func aLongAnswerScrollsFromTheKeyboard() async {
        self.model.pieces = [(0 ..< 80).map { "Absatz \($0)\n\n" }.joined()]
        await self.open()
        defer { self.controller.close() }
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.controller.panel.firstResponder === self.controller.panel.editor)
        await self.ask()
        self.controller.panel.contentView?.layoutSubtreeIfNeeded()
        #expect(self.view.answerScroll.frame.height == AIQueryView.maximumAnswerHeight)
        #expect(self.view.answerView.frame.width == self.view.answerScroll.contentView.bounds.width)
        #expect(self.view.answerScroll.frame.width == PopupPanel.width)
        let top = self.view.answerScroll.contentView.bounds.minY
        await self.press(#selector(NSResponder.moveDown(_:)))
        #expect(self.view.answerScroll.contentView.bounds.minY >= top)
        await self.press(#selector(NSResponder.moveUp(_:)))
        await self.press(#selector(NSResponder.moveLeft(_:)))
        await self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.controller.panel.firstResponder === self.view.answerView)
    }

    /// With little room below the button, the answer gets less high, and the panel stays on the screen.
    @Test func aLongAnswerStaysOnTheScreen() async throws {
        let screen = try #require(NSScreen.screens.first).visibleFrame
        self.window.setFrameOrigin(screen.origin)
        self.button.setFrameOrigin(NSPoint(x: self.button.frame.minX, y: 350))
        self.model.pieces = [(0 ..< 80).map { "Absatz \($0)\n\n" }.joined()]
        await self.open()
        defer { self.controller.close() }
        await self.ask()
        let panel = self.controller.panel
        panel.layoutIfNeeded()
        #expect(panel.frame.minY >= screen.minY)
        #expect(panel.contentView?.frame.size == panel.frame.size)
        #expect(self.view.answerScroll.frame.height < AIQueryView.maximumAnswerHeight)
        #expect(self.view.answerScroll.frame.height > 0)
    }

    @Test func linksOpenAndCheckboxesDoNothing() {
        #expect(self.controller.textView(self.view.answerView, clickedOnLink: "https://example.com", at: 0) == true)
        #expect(self.controller.textView(self.view.answerView, clickedOnLink: NoteStyler.checkboxLink, at: 0) == true)
        #expect(self.model.opened == ["https://example.com"])
        var settings = TypographySettings.standard
        settings.lineLength = .narrow
        self.controller.apply(settings)
        #expect(self.view.answerView.columnWidth == NoteStyler(settings: settings).columnWidth)
        #expect(AIQueryView(coder: NSCoder()) == nil)
    }

    /// Nothing is connected yet.
    @Test func aPopupOnItsOwnDoesNothing() async {
        let controller = AIQueryController()
        #expect(controller.title(Self.note) == "list.org")
        #expect(controller.currentSource() == nil)
        #expect(controller.canInsert() == false)
        #expect(controller.hasKey(.claude) == true)
        #expect(controller.choice() == .standard)
        #expect(await controller.onSave("") == false)
        #expect(await controller.collect([]) == AIAttachments())
        controller.onMissingKey()
        controller.onInsert("")
        controller.onOpenLink("")
        controller.onVisibilityChange(true)
        try? await controller.answer(AIQuery(message: "", attachments: [], choice: .standard)) { _ in }
        #expect(controller.pasteboard === NSPasteboard.general)
    }
}

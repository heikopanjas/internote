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
        /// What it wants to read before the pieces, and whether it may.
        var links: [LinkRequest] = []
        var allowed: [Bool] = []
        /// What the popup said when a link was about to be read.
        var states: [String] = []
        var websites: [String] = []
        var outcome = LinkReport.Outcome.read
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
        let states = { [view = self.controller.view] in view.stateLabel.stringValue }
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
            return AIAttachments(notes: sources.map { AIAttachment(title: "\($0)", text: "12345", sharing: .public) })
        }
        self.controller.answer = { query, handlers async throws(AIError) in
            model.queries.append(query)
            for link in model.links {
                handlers.onProgress(.text("Ich lese erst."))
                handlers.onProgress(.discarded)
                let isAllowed = await handlers.allows(link)
                model.allowed.append(isAllowed)
                guard Task.isCancelled == false else {
                    throw .stopped
                }
                if isAllowed == true {
                    handlers.onReading(link)
                    model.states.append(states())
                }
                handlers.onReport(LinkReport(request: link, outcome: isAllowed == true ? model.outcome : .refused))
            }
            for piece in model.pieces {
                handlers.onProgress(.text(piece))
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
                    message: "Was fehlt?", attachments: [AIAttachment(title: "note(file:///notes/list.org)", text: "12345", sharing: .public)],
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
        self.controller.currentSource = { .selection("Milch", of: "Milch", in: Self.note) }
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

    @Test func privateNotesAreNamedAndStayHere() async {
        self.controller.collect = { _ in AIAttachments(withheld: ["A", "B"]) }
        self.model.pieces = ["Ja"]
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.withheldLabel.isHidden == false)
        #expect(self.view.withheldLabel.stringValue == "Private, not sent: “A”, “B”.")
        #expect(self.view.withheldLabel.toolTip == "A\nB")
        #expect(self.view.leftOutLabel.isHidden == true)
        await self.ask()
        #expect(self.model.queries.map(\.attachments) == [[]])
        #expect(self.view.question == nil)
    }

    static let mixed = [
        AIAttachment(title: "Offen", text: "a", sharing: .public), AIAttachment(title: "Tagebuch", text: "[[id:1]]", sharing: .protected)
    ]

    @Test func protectedNotesAreSentOnlyAfterAQuestion() async {
        self.controller.collect = { _ in AIAttachments(notes: Self.mixed) }
        self.model.pieces = ["Ja"]
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.withheldLabel.isHidden == true)
        await self.ask()
        #expect(self.view.question == "Send the protected note “Tagebuch” to Claude?")
        #expect(self.view.questionLabel.toolTip == "Tagebuch")
        #expect(self.model.spoken == ["Send the protected note “Tagebuch” to Claude?"])
        #expect(self.view.stateLabel.stringValue == "Nothing is sent yet.")
        #expect([self.view.allowButton, self.view.refuseButton, self.view.stopButton].map(\.title) == ["Send  ⌘↩", "Send Without  ⌘D", "Cancel  esc"])
        #expect([self.view.allowButton, self.view.refuseButton, self.view.stopButton].map(\.isHidden) == [false, false, false])
        #expect(self.view.progress.isHidden == true)
        // Neither Return nor the key for websites sends anything.
        await self.press(#selector(NSResponder.insertNewline(_:)))
        self.controller.alwaysAllow(nil)
        #expect(self.model.queries.isEmpty == true)
        #expect(self.press("\r") == true)
        await self.controller.answerTask?.value
        #expect(self.model.queries.map(\.attachments) == [Self.mixed])
        #expect(self.model.queries.last?.canReadLinks == true)
        #expect(self.controller.text == "Ja")
        #expect(self.view.stopButton.title == "Stop  esc")
        // The next question asks again; ⌘D leaves them out, with their links.
        await self.ask("Und jetzt?")
        #expect(self.press("d") == true)
        await self.controller.answerTask?.value
        #expect(self.model.queries.last?.attachments == [Self.mixed[0]])
        #expect(self.model.queries.last?.message == "Und jetzt?")
        #expect(self.model.queries.last?.canReadLinks == false)
    }

    @Test func escapeGoesBackAndKeepsTheEarlierAnswer() async {
        self.controller.collect = { _ in AIAttachments(notes: Self.mixed) }
        self.model.pieces = ["Ja"]
        await self.open()
        defer { self.controller.close() }
        await self.ask()
        await self.press(#selector(NSResponder.cancelOperation(_:)))
        #expect(self.controller.isShown == true)
        #expect(self.view.hasAnswer == false)
        await self.press(#selector(NSResponder.insertNewline(_:)))
        self.controller.allow(nil)
        await self.controller.answerTask?.value
        await self.ask("Und?")
        #expect(self.controller.text == "Ja")
        #expect(self.view.copyButton.isHidden == true)
        self.controller.panel.onClose()
        #expect(self.view.stateLabel.stringValue == "The answer is complete.")
        #expect(self.view.copyButton.isHidden == false)
        #expect(self.model.queries.count == 1)
        // A message that was deleted meanwhile isn't sent.
        await self.press(#selector(NSResponder.insertNewline(_:)))
        self.controller.panel.field.stringValue = ""
        self.controller.allow(nil)
        #expect(self.view.question == nil)
        #expect(self.model.queries.count == 1)
    }

    @Test func manyProtectedNotesAreCounted() async {
        self.controller.collect = { _ in AIAttachments(notes: ["A", "B", "C", "D", "E"].map { AIAttachment(title: $0, text: "") }) }
        await self.open()
        defer { self.controller.close() }
        await self.ask()
        #expect(self.view.question == "Send 5 protected notes to Claude?\n“A”, “B”, “C”, and 2 more")
        #expect(self.view.questionLabel.toolTip == "A\nB\nC\nD\nE")
        // The question was about these notes only.
        self.controller.mentionPicker.onTake(Self.home)
        #expect(self.view.question == nil)
        await self.controller.collectTask?.value
        #expect(self.model.queries.isEmpty == true)
    }

    /// Another app can make a note private while the popup is open.
    @Test func aChangedNoteIsLookedAtAgain() async {
        self.controller.notesChanged()
        #expect(self.controller.refreshTask == nil)
        self.controller.collect = { _ in AIAttachments(notes: Self.mixed) }
        await self.open()
        defer { self.controller.close() }
        await self.ask()
        // Without a difference the question stays.
        self.controller.notesChanged()
        self.controller.notesChanged()
        await self.controller.refreshTask?.value
        await self.controller.collectTask?.value
        #expect(self.view.question != nil)
        self.controller.collect = { _ in AIAttachments(notes: [Self.mixed[0]], withheld: ["Tagebuch"]) }
        self.controller.notesChanged()
        await self.controller.refreshTask?.value
        await self.controller.collectTask?.value
        #expect(self.view.question == nil)
        #expect(self.view.withheldLabel.stringValue == "Private, not sent: “Tagebuch”.")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
        #expect(self.model.queries.map(\.attachments) == [[Self.mixed[0]]])
    }

    /// Neither Return nor a question that is already open sends anything between a change and the next look at the notes.
    @Test(arguments: [true, false])
    func aChangeStopsSendingAtOnce(isAsked: Bool) async {
        self.controller.collect = { _ in AIAttachments(notes: isAsked == true ? Self.mixed : [Self.mixed[0]]) }
        await self.open()
        defer { self.controller.close() }
        await self.type("Was fehlt?")
        if isAsked == true {
            await self.press(#selector(NSResponder.insertNewline(_:)))
            #expect(self.view.question != nil)
        }
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        self.controller.collect = { _ in
            for await _ in gate {}
            return AIAttachments(withheld: ["Offen", "Tagebuch"])
        }
        self.controller.notesChanged()
        let send = {
            self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            self.controller.allow(nil)
            self.controller.refuse(nil)
        }
        send()
        await self.controller.refreshTask?.value
        send()
        #expect(self.controller.answerTask == nil)
        open.finish()
        await self.controller.collectTask?.value
        #expect(self.view.question == nil)
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
        #expect(self.model.queries.map(\.attachments) == [[]])
    }

    /// What was found before a change is out of date, also when it arrives after it.
    @Test func whatIsStillBeingGatheredDoesntCountAfterAChange() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        self.controller.collect = { _ in
            for await _ in gate {}
            return AIAttachments(notes: [Self.mixed[0]])
        }
        self.controller.show(over: self.window, under: self.button)
        defer { self.controller.close() }
        let first = self.controller.collectTask
        await Task.yield()
        self.controller.collect = { _ in AIAttachments(withheld: ["Offen"]) }
        self.controller.notesChanged()
        open.finish()
        await first?.value
        #expect(self.controller.attachments?.notes.isEmpty != false)
        await self.controller.refreshTask?.value
        await self.controller.collectTask?.value
        #expect(self.controller.attachments == AIAttachments(withheld: ["Offen"]))
    }

    /// Nobody said that the note changed, but the last look before sending finds out, also after the user agreed.
    @Test(arguments: [true, false])
    func theNotesAreLookedAtOnceMoreBeforeSending(isAsked: Bool) async {
        self.controller.collect = { _ in AIAttachments(notes: isAsked == true ? Self.mixed : [Self.mixed[0]]) }
        await self.open()
        defer { self.controller.close() }
        await self.type("Was fehlt?")
        self.controller.collect = { _ in AIAttachments(withheld: ["Offen", "Tagebuch"]) }
        await self.press(#selector(NSResponder.insertNewline(_:)))
        if isAsked == true {
            self.controller.allow(nil)
        }
        await self.controller.answerTask?.value
        #expect(self.model.queries.isEmpty == true)
        #expect(self.view.stateLabel.stringValue.contains("nothing was sent") == true)
        await self.controller.refreshTask?.value
        await self.controller.collectTask?.value
        #expect(self.view.withheldLabel.stringValue == "Private, not sent: “Offen”, “Tagebuch”.")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
        #expect(self.model.queries.map(\.attachments) == [[]])
    }

    /// A change during that last look has them looked at again, and stopping then sends nothing.
    @Test func theLastLookIsTheLatest() async {
        await self.open()
        defer { self.controller.close() }
        await self.type("Was fehlt?")
        let expected = self.controller.attachments ?? AIAttachments()
        var count = 0
        self.controller.collect = { [controller = self.controller] _ in
            count += 1
            if count == 1 {
                controller.notesChanged()
            }
            return count == 1 ? AIAttachments() : expected
        }
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
        #expect(self.model.queries.map(\.attachments) == [expected.notes])
        await self.controller.refreshTask?.value
        await self.controller.collectTask?.value
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        self.controller.stop(nil)
        await self.controller.answerTask?.value
        #expect(self.model.queries.count == 1)
        #expect(self.view.stateLabel.stringValue.hasPrefix("Stopped.") == true)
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

    // MARK: - Links

    static let address = "https://example.com/a?q=\(String(repeating: "lang", count: 100))"

    /// Asks a question and waits until the user is asked about a link.
    func askUntilAsked(_ links: [LinkRequest]) async {
        self.model.links = links
        self.controller.panel.field.stringValue = "Was steht da?"
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(await waitUntil { self.view.question != nil } == true)
    }

    func press(_ key: String, _ modifiers: NSEvent.ModifierFlags = .command, isRepeat: Bool = false) -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: self.controller.panel.windowNumber, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: isRepeat, keyCode: 0)
        return event.map { self.controller.panel.performKeyEquivalent(with: $0) } ?? false
    }

    @Test func thePopupSaysWhetherLinksCanBeRead() async {
        self.controller.collect = { sources in
            return AIAttachments(notes: sources.map { AIAttachment(title: "\($0)", text: $0 == .note(Self.note) ? "[[id:123]]" : "", sharing: .public) })
        }
        self.controller.currentSource = { nil }
        await self.open()
        #expect(self.view.linksLabel.isHidden == true)
        await self.type("https://example.com ")
        #expect(self.view.linksLabel.isHidden == false)
        #expect(self.view.linksLabel.stringValue == "Internote asks you before a link is read, except for public notes.")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
        #expect(self.model.queries.last?.canReadLinks == true)
        await self.ask("Nichts")
        #expect(self.view.linksLabel.isHidden == true)
        #expect(self.model.queries.last?.canReadLinks == false)
        self.controller.close()
        self.controller.currentSource = { .note(Self.note) }
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.linksLabel.isHidden == false)
    }

    @Test func eachLinkIsAskedAboutWithItsWholeAddress() async throws {
        let page = LinkRequest.page(try #require(WebAddress(Self.address)))
        self.model.pieces = ["Fertig."]
        await self.open()
        defer { self.controller.close() }
        await self.askUntilAsked([.note("Rezepte"), page, .note("Tagebuch")])
        #expect(self.view.questionLabel.stringValue == "Let Claude read the note “Rezepte”?")
        #expect(self.view.stateLabel.stringValue == "Waiting for you")
        #expect(self.view.answerView.string == "")
        #expect([self.view.stopButton, self.view.allowButton, self.view.refuseButton].map(\.isHidden) == [false, false, false])
        // Neither Return nor a key that is held down allows anything.
        await self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.press("\r", isRepeat: true) == true)
        #expect(self.model.allowed.isEmpty == true)
        #expect(self.press("\r") == true)
        #expect(await waitUntil { self.view.questionLabel.stringValue.contains(Self.address) } == true)
        #expect(self.view.linksLabel.stringValue == "Read: “Rezepte”.")
        // All of the address shows, on several lines.
        self.controller.panel.contentView?.layoutSubtreeIfNeeded()
        #expect(self.view.questionLabel.frame.height > 3 * 15)
        #expect(self.view.questionLabel.frame.height >= self.view.questionLabel.intrinsicContentSize.height)
        #expect(self.press("d") == true)
        #expect(await waitUntil { self.view.questionLabel.stringValue.contains("Tagebuch") } == true)
        self.model.outcome = .shortened
        self.view.allowButton.performClick(nil)
        await self.controller.answerTask?.value
        #expect(self.model.allowed == [true, false, true])
        #expect(self.view.linksLabel.stringValue == "Read: “Rezepte”, “Tagebuch” (only the beginning). Not allowed: \(Self.address.dropFirst(8)).")
        #expect(self.view.question == nil)
        #expect(self.view.allowButton.isHidden == true)
        #expect(self.controller.text == "Fertig.")
        #expect(self.model.spoken.count == 4)
        #expect(self.model.inserted.isEmpty == true)
        // Without a question, ⌘↩ inserts the answer again.
        self.controller.allow(nil)
        #expect(self.press("\r") == true)
        #expect(self.model.inserted == ["Fertig."])
    }

    @Test func aPrivateLinkIsNamed() async {
        self.model.outcome = .withheld
        await self.open()
        defer { self.controller.close() }
        await self.askUntilAsked([.note("Tagebuch")])
        self.controller.allow(nil)
        await self.controller.answerTask?.value
        #expect(self.view.linksLabel.stringValue == "Private, not read: “Tagebuch”.")
    }

    @Test func readingShowsWhat() async throws {
        let page = LinkRequest.page(try #require(WebAddress("https://example.com/a")))
        self.model.outcome = .failed
        await self.open()
        defer { self.controller.close() }
        await self.askUntilAsked([page])
        self.controller.allow(nil)
        #expect(await waitUntil { self.controller.reports.isEmpty == false } == true)
        await self.controller.answerTask?.value
        #expect(self.view.linksLabel.stringValue == "Couldn't be read: example.com/a.")
        #expect(self.model.states == ["Reading example.com/a…"])
    }

    @Test func aWebsiteCanBeAllowedForGood() async throws {
        let model = self.model
        self.controller.onAlwaysAllow = { model.websites.append($0.name) }
        self.controller.allowedWebsites = { model.websites.compactMap(WebDomain.init) }
        await self.open()
        defer { self.controller.close() }
        await self.askUntilAsked([.note("A"), .page(try #require(WebAddress("https://www.github.com/a"))), .page(try #require(WebAddress("https://gnu.org/")))])
        // Notes are always asked about.
        #expect(self.view.alwaysAllowButton.isHidden == true)
        #expect(self.press("\r", [.command, .shift]) == true)
        #expect(self.model.allowed.isEmpty == true)
        self.controller.allow(nil)
        #expect(await waitUntil { self.view.alwaysAllowButton.isHidden == false } == true)
        #expect(self.view.alwaysAllowButton.title == "Always Allow github.com  ⇧⌘↩")
        #expect(self.press("\r", [.command, .shift], isRepeat: true) == true)
        #expect(self.model.websites.isEmpty == true)
        #expect(self.press("\r", [.command, .shift]) == true)
        #expect(await waitUntil { self.view.alwaysAllowButton.title.contains("gnu.org") } == true)
        self.view.alwaysAllowButton.performClick(nil)
        await self.controller.answerTask?.value
        #expect(self.model.websites == ["github.com", "gnu.org"])
        #expect(self.model.allowed == [true, true, true])
        #expect(self.view.alwaysAllowButton.isHidden == true)
        #expect(self.press("\r", [.command, .shift]) == true)
        #expect(self.model.websites.count == 2)
        self.model.links = []
        self.controller.panel.field.stringValue = ""
        // On these websites the model needs no link.
        await self.ask("Wie viele?")
        #expect(self.view.linksLabel.stringValue == "Internote asks you before a link is read, except for public notes and the websites you always allow.")
        #expect(self.model.queries.last?.canReadLinks == true)
        #expect(self.model.queries.last?.websites.map(\.name) == ["github.com", "gnu.org"])
    }

    @Test func stoppingAnswersAnOpenQuestion() async {
        await self.open()
        defer { self.controller.close() }
        await self.askUntilAsked([.note("A"), .note("B")])
        await self.press(#selector(NSResponder.cancelOperation(_:)))
        await self.controller.answerTask?.value
        #expect(self.controller.isShown == true)
        #expect(self.model.allowed == [false])
        #expect(self.view.question == nil)
        #expect(self.controller.reports.isEmpty == true)
        #expect(self.view.stateLabel.stringValue == "Stopped. The answer from Claude isn't complete.")
    }

    /// The model asked for a link, and Internote was still reading it when the user pressed Stop. Nothing may ask then, or change what shows.
    @Test func anAnswerThatWasStoppedDoesntAskAnymore() async {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let model = self.model
        self.controller.answer = { _, handlers async throws(AIError) in
            for await _ in gate {}
            model.allowed.append(await handlers.allows(.note("A")))
            handlers.onProgress(.text("zu spät"))
            handlers.onReading(.note("A"))
            handlers.onReport(LinkReport(request: .note("A"), outcome: .refused))
            throw .stopped
        }
        await self.open()
        defer { self.controller.close() }
        await self.type("Was fehlt?")
        self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await Task.yield()
        self.controller.stop(nil)
        open.finish()
        await self.controller.answerTask?.value
        #expect(model.allowed == [false])
        #expect(self.view.question == nil)
        #expect(self.controller.text.isEmpty == true)
        #expect(self.controller.reports.isEmpty == true)
        #expect(self.view.stateLabel.stringValue.hasPrefix("Stopped.") == true)
        #expect(self.model.spoken.contains { $0.contains("“A”") } == false)
        // The next question works as ever.
        self.controller.answer = { _, handlers async throws(AIError) in handlers.onProgress(.text("Ja")) }
        await self.ask("Und jetzt?")
        #expect(self.controller.text == "Ja")
    }

    /// Consent that comes together with Stop is none.
    @Test func stoppingRightAfterAllowingReadsNothing() async {
        await self.open()
        defer { self.controller.close() }
        await self.askUntilAsked([.note("A")])
        self.controller.allow(nil)
        self.controller.stop(nil)
        await self.controller.answerTask?.value
        #expect(self.model.allowed == [false])
        #expect(self.model.states.isEmpty == true)
        #expect(self.view.question == nil)
    }

    @Test func aQuestionWaitsWhileThePopupIsClosed() async {
        self.model.pieces = ["Ja"]
        await self.open()
        await self.askUntilAsked([.note("A")])
        self.controller.close()
        #expect(self.model.allowed.isEmpty == true)
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.question == "Let Claude read the note “A”?")
        #expect(self.view.allowButton.isHidden == false)
        self.controller.refuse(nil)
        await self.controller.answerTask?.value
        #expect(self.model.allowed == [false])
        #expect(self.controller.text == "Ja")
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

    @Test func notesInTheTrashAreNamed() async {
        self.controller.collect = { _ in AIAttachments(deleted: ["Alt", "Älter"]) }
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.deletedLabel.isHidden == false)
        #expect(self.view.deletedLabel.stringValue == "In the Trash, not sent: “Alt”, “Älter”.")
        #expect(self.view.deletedLabel.toolTip == "Alt\nÄlter")
        #expect(self.view.summaryLabel.stringValue.hasSuffix("without any note.") == true)
        self.controller.collect = { _ in AIAttachments() }
        self.controller.notesChanged()
        await self.controller.refreshTask?.value
        await self.controller.collectTask?.value
        #expect(self.view.deletedLabel.isHidden == true)
    }

    /// Deleted after the popup showed it: the last look finds that, and nothing is sent.
    @Test func aNoteDeletedAfterThePreviewIsNotSent() async {
        await self.open()
        defer { self.controller.close() }
        self.controller.collect = { _ in AIAttachments(deleted: ["Einkauf"]) }
        await self.ask()
        #expect(self.model.queries.isEmpty == true)
    }

    /// Some notes may be missing, so Return looks for them again instead of sending the rest.
    @Test func nothingIsSentWhileNotesCantBeLookedFor() async {
        let incomplete = AIAttachments(unsearched: [Self.home, Mention(kind: .tag, name: "food")])
        self.controller.collect = { _ in incomplete }
        await self.open()
        defer { self.controller.close() }
        #expect(self.view.unsearchedLabel.isHidden == false)
        #expect(self.view.unsearchedLabel.stringValue == "Internote couldn't look for the notes of @Home_Office, #food. Press Return to try again, or remove them.")
        await self.ask()
        #expect(self.model.queries.isEmpty == true)
        self.controller.collect = { _ in AIAttachments() }
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.controller.collectTask?.value
        #expect(self.model.queries.isEmpty == true)
        #expect(self.view.unsearchedLabel.isHidden == true)
        #expect(self.controller.panel.field.stringValue == "Was fehlt?")
        await self.press(#selector(NSResponder.insertNewline(_:)))
        await self.controller.answerTask?.value
        #expect(self.model.queries.count == 1)
        // The last look, right before sending, counts too.
        self.controller.collect = { _ in incomplete }
        await self.ask("Und jetzt?")
        #expect(self.model.queries.count == 1)
    }

    /// Saves wait until the test lets them end.
    func holdSaves() -> (end: (Bool) -> Void, texts: () -> [String]) {
        let (results, end) = AsyncStream.makeStream(of: Bool.self)
        let model = self.model
        self.controller.onSave = { text in
            model.saved.append(text)
            for await result in results {
                return result
            }
            return false
        }
        return ({ end.yield($0) }, { model.saved })
    }

    func answered(_ text: String, to question: String = "?") async {
        self.model.pieces = [text]
        await self.ask(question)
    }

    @Test func anAnswerIsSavedOnce() async {
        let saves = self.holdSaves()
        await self.open()
        await self.answered("Ja")
        #expect(self.view.saveButton.isEnabled == true)
        self.controller.saveAnswer(nil)
        #expect(self.view.saveButton.isEnabled == false)
        let task = self.controller.saveTask
        self.controller.saveAnswer(nil)
        // Enough for a second save, which would otherwise wait forever instead of failing here.
        saves.end(true)
        saves.end(true)
        await task?.value
        await self.controller.saveTask?.value
        #expect(saves.texts() == ["Ja"])
        #expect(self.view.saveButton.isEnabled == true)
        #expect(self.controller.isShown == false)
    }

    /// The first answer was still being saved when the next question went out.
    @Test(arguments: [true, false], [true, false])
    func theEndOfASaveDoesntTouchTheNextAnswer(isSaved: Bool, isAnswered: Bool) async {
        var unsaved: [String] = []
        self.controller.onUnsaved = { unsaved.append($0) }
        let saves = self.holdSaves()
        await self.open()
        defer { self.controller.close() }
        await self.answered("Erste")
        self.controller.saveAnswer(nil)
        self.model.isEndless = isAnswered == false
        if isAnswered == true {
            await self.answered("Zweite")
        }
        else {
            self.model.pieces = ["Zweite"]
            self.controller.panel.field.stringValue = "?"
            self.controller.panel.editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            #expect(await waitUntil { self.view.answerView.string == "Zweite" })
        }
        let state = self.view.stateLabel.stringValue
        saves.end(isSaved)
        await self.controller.saveTask?.value
        #expect(saves.texts() == ["Erste"])
        #expect(self.controller.isShown == true)
        #expect(self.controller.text == "Zweite")
        #expect(self.view.stateLabel.stringValue == state)
        #expect(unsaved == (isSaved == true ? [] : ["Erste"]))
        self.controller.stop(nil)
        await self.controller.answerTask?.value
    }

    /// Opened again, the popup is there for something else. A save that failed still says so, and can be tried again.
    @Test func aSaveOnlyClosesThePopupItWasStartedIn() async {
        let saves = self.holdSaves()
        await self.open()
        defer { self.controller.close() }
        await self.answered("Ja")
        self.controller.saveAnswer(nil)
        self.controller.close()
        await self.open()
        saves.end(true)
        await self.controller.saveTask?.value
        #expect(self.controller.isShown == true)
        self.controller.saveAnswer(nil)
        saves.end(false)
        await self.controller.saveTask?.value
        #expect(self.view.stateLabel.stringValue == "Internote couldn't save the answer as a note.")
        #expect(self.controller.text == "Ja")
        self.controller.saveAnswer(nil)
        saves.end(true)
        await self.controller.saveTask?.value
        #expect(saves.texts() == ["Ja", "Ja", "Ja"])
        #expect(self.controller.isShown == false)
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
        #expect(self.view.answerScroll.frame.width == FieldPopupPanel.width)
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
    @Test func aPopupOnItsOwnDoesNothing() async throws {
        let controller = AIQueryController()
        #expect(controller.title(Self.note) == "list.org")
        #expect(controller.currentSource() == nil)
        #expect(controller.canInsert() == false)
        #expect(controller.hasKey(.claude) == true)
        #expect(controller.choice() == .standard)
        #expect(await controller.onSave("") == false)
        controller.onUnsaved("")
        #expect(await controller.collect([]) == AIAttachments())
        controller.onMissingKey()
        controller.onInsert("")
        controller.onOpenLink("")
        controller.onVisibilityChange(true)
        let handlers = AIAnswerHandlers()
        handlers.onProgress(.discarded)
        handlers.onReading(.note(""))
        controller.onAlwaysAllow(try #require(WebDomain("a.org")))
        #expect(controller.allowedWebsites().isEmpty == true)
        handlers.onReport(LinkReport(request: .note(""), outcome: .read))
        #expect(await handlers.allows(.note("")) == false)
        try? await controller.answer(AIQuery(message: "", attachments: [], choice: .standard), handlers)
        #expect(controller.pasteboard === NSPasteboard.general)
    }
}

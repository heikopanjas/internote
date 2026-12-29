import AppKit
import Testing

@testable import Internote

@MainActor
struct CaptureControllerTests {
    let screen = NSRect(x: 0, y: 0, width: 1200, height: 900)

    func make(screen: NSRect? = NSRect(x: 0, y: 0, width: 1200, height: 900)) -> CaptureController {
        return CaptureController(screens: ScreenLocatorStub(visibleFrame: screen))
    }

    @Test func showOpensThePanelCenteredOnThePointersScreen() {
        let controller = self.make(screen: NSScreen.testFrame)
        defer { controller.panel.orderOut(nil) }
        controller.show()
        #expect(controller.panel.isVisible == true)
        #expect(controller.panel.frame == CaptureController.frame(in: NSScreen.testFrame))
        #expect(controller.panel.firstResponder === controller.titleView.textView)
        #expect(controller.textView.textLayoutManager != nil)
    }

    @Test func withoutAScreenThePanelKeepsItsFrame() {
        let controller = self.make(screen: nil)
        defer { controller.panel.orderOut(nil) }
        let frame = CaptureController.frame(in: NSScreen.testFrame)
        controller.panel.setFrame(frame, display: false)
        controller.show()
        #expect(controller.panel.frame == frame)
    }

    @Test func thePanelIsCenteredAndShrinksOnSmallScreens() {
        #expect(CaptureController.frame(in: NSRect(x: 0, y: 0, width: 1200, height: 900)) == NSRect(x: 40, y: 130, width: 1120, height: 640))
        #expect(CaptureController.frame(in: NSRect(x: 10, y: 20, width: 400, height: 200)) == NSRect(x: 10, y: 20, width: 400, height: 200))
    }

    @Test func draftReadsTheTitleAndTheText() {
        let controller = self.make()
        controller.titleView.show("Einkauf")
        controller.textView.string = "- [ ] Milch"
        #expect(controller.draft == CaptureDraft(title: "Einkauf", text: "- [ ] Milch"))
    }

    @Test func theTitleLeadsToTheTextAndTheFocusIsKept() throws {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.show()
        let title = controller.titleView.textView
        title.insertText("Einkauf", replacementRange: NSRange(location: NSNotFound, length: 0))
        title.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(controller.panel.firstResponder === controller.textView)
        #expect(controller.draft == CaptureDraft(title: "Einkauf"))
        self.type("Milch", in: controller)
        // Title and text share the panel's undo history.
        #expect(title.undoManager === controller.textView.undoManager)
        // Reopening goes on where the draft was left.
        controller.cancel()
        controller.show()
        #expect(controller.panel.firstResponder === controller.textView)
        #expect(controller.draft == CaptureDraft(title: "Einkauf", text: "Milch"))
        controller.textView.doCommand(by: #selector(NSResponder.insertBacktab(_:)))
        #expect(controller.panel.firstResponder === title)
        // The checklist is the text's.
        controller.toggleList(.checkbox)
        #expect(controller.panel.firstResponder === controller.textView)
        #expect(controller.textView.string == "- [ ] Milch")
        #expect(controller.titleView.title == "Einkauf")
        // Escape in the title closes the panel.
        controller.panel.makeFirstResponder(title)
        title.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        #expect(controller.panel.isVisible == false)
    }

    @Test func namesTypedInTheTitleGoToTheBar() async {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        var saved: [CaptureDraft] = []
        controller.onSave = { draft in
            saved.append(draft)
            return true
        }
        controller.show()
        for character in "Milch @home" {
            controller.titleView.textView.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        controller.save()
        await controller.saveTask?.value
        #expect(saved == [CaptureDraft(title: "Milch", mentions: [Mention(kind: .context, name: "home")])])
        #expect(controller.draft.isEmpty == true)
        #expect(controller.textView.undoManager?.canUndo == false)
        #expect(controller.panel.firstResponder === controller.titleView.textView)
    }

    @Test func theSharingGoesWithTheDraft() async {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        var saved: [CaptureDraft] = []
        controller.onSave = { draft in
            saved.append(draft)
            // Nothing changes while it is saved.
            controller.set(sharing: .public)
            return true
        }
        controller.show()
        controller.titleView.show("Tagebuch")
        controller.properties.onSetSharing(.protected)
        controller.header.sharingBadge.onChoose(.public)
        #expect(controller.header.sharingBadge.own == .public)
        controller.panel.onSetSharing(.private)
        #expect(controller.sharing == .private)
        #expect(controller.panel.sharing == .private)
        controller.textView.undoManager?.undo()
        #expect(controller.sharing == nil)
        controller.textView.undoManager?.redo()
        #expect(controller.sharing == .private)
        controller.set(sharing: .private)
        // Escape keeps it, and a sharing alone is no note.
        controller.cancel()
        controller.show()
        #expect(controller.sharing == .private)
        #expect(CaptureDraft(sharing: .private).isEmpty == true)
        controller.save()
        await controller.saveTask?.value
        #expect(saved == [CaptureDraft(title: "Tagebuch", sharing: .private)])
        #expect(controller.sharing == nil)
    }

    @Test func theDraftsPropertiesOpenFromThePanel() async throws {
        let controller = self.make(screen: NSScreen.testFrame)
        defer { controller.panel.orderOut(nil) }
        let popup = controller.properties
        let click = { (time: TimeInterval) in
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: time, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
        }
        controller.show()
        controller.textView.string = "- [ ] *Milch*"
        #expect(controller.panel.titleBar.propertiesButton.target === controller)
        controller.popups.currentEvent = { click(1) }
        controller.clickedPropertiesButton(nil)
        await popup.loadTask?.value
        #expect(popup.isShown == true)
        #expect(popup.panel.parent === controller.panel)
        #expect(controller.panel.titleBar.propertiesButton.isFilled == true)
        #expect(popup.sizeLabel.stringValue == "1 word, 5 characters")
        #expect(popup.pathLabel.isHiddenOrHasHiddenAncestor == true)
        popup.sharingButton.onChoose(.private)
        #expect(controller.sharing == .private)
        #expect(popup.sharingButton.own == .private)
        controller.header.propertiesDisplay[.mentions] = .popup
        popup.propertiesDisplay[.mentions] = .popup
        let home = Mention(kind: .context, name: "Home")
        controller.set(home, isOn: true)
        popup.reload()
        #expect(controller.mentionBar.isHidden == true)
        #expect(popup.mentionBar.mentions.map(\.mention) == [home])
        try #require(popup.mentionBar.chips.first).removeButton.performClick(nil)
        #expect(controller.mentions.isEmpty == true)
        #expect(popup.mentionBar.mentions.isEmpty == true)
        // A click on the button makes the panel the key window first.
        controller.popups.currentEvent = { click(2) }
        controller.panel.becomeKey()
        controller.clickedPropertiesButton(nil)
        #expect(popup.isShown == false)
        #expect(controller.panel.titleBar.propertiesButton.isFilled == false)
        #expect(controller.panel.isVisible == true)
        // The menu's command opens it, and it goes away with the panel.
        controller.panel.toggleProperties(nil)
        #expect(popup.isShown == true)
        controller.cancel()
        #expect(popup.isShown == false)
        #expect(controller.panel.isVisible == false)
    }

    @Test func theHeaderCanShowTheDraftsSize() async {
        let controller = self.make(screen: NSScreen.testFrame)
        defer { controller.panel.orderOut(nil) }
        let line = controller.header.propertyLine
        line.updateDelay = .milliseconds(1)
        controller.onSave = { _ in true }
        // A draft has neither a file nor dates.
        controller.header.propertiesDisplay = PropertiesDisplay(places: [.created: .header, .modified: .both, .file: .both, .size: .header])
        await line.loadTask?.value
        #expect(line.shownText == "0 words")
        controller.show()
        self.type("Milch und Brot", in: controller)
        await line.waitTask?.value
        await line.loadTask?.value
        #expect(line.shownText == "3 words")
        controller.save()
        await controller.saveTask?.value
        await line.waitTask?.value
        await line.loadTask?.value
        #expect(line.shownText == "0 words")
    }

    /// While the draft is saved nothing about it changes, and afterwards it can again.
    @Test func aFailedSaveGivesTheSharingBack() async {
        let controller = self.make(screen: NSScreen.testFrame)
        defer { controller.panel.orderOut(nil) }
        let menu = controller.properties.sharingButton
        var wasEnabled = true
        controller.onSave = { _ in
            wasEnabled = menu.isEnabled
            return false
        }
        controller.show()
        controller.titleView.show("Tagebuch")
        controller.panel.toggleProperties(nil)
        #expect(menu.isEnabled == true)
        controller.save()
        await controller.saveTask?.value
        #expect(wasEnabled == false)
        #expect(menu.isEnabled == true)
        controller.cancel()
    }

    @Test func theTitleBarLooksLikeTheMainWindows() throws {
        let controller = self.make()
        let main = MainWindowController(reloadDelay: .milliseconds(1))
        defer {
            controller.panel.orderOut(nil)
            main.window.orderOut(nil)
        }
        controller.show()
        main.show()
        let bar = controller.panel.titleBar
        /// The places of the bar, its first button, and the window buttons, from the window's top left.
        func places(_ bar: WindowTitleBarView, _ first: NSView, in window: NSWindow) throws -> [NSRect] {
            window.contentView?.layoutSubtreeIfNeeded()
            WindowTitleBarView.placeButtons(of: window)
            let buttons = try [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].map { try #require(window.standardWindowButton($0)) }
            let height = window.frame.height
            return ([first] + buttons).map { $0.convert($0.bounds, to: nil).offsetBy(dx: 0, dy: -height) } + [NSRect(x: 0, y: bar.frame.maxY - height, width: 0, height: bar.frame.height)]
        }
        let panelPlaces = try places(bar, bar.propertiesButton, in: controller.panel)
        let mainPlaces = try places(main.titleBar, main.titleBar.sidebarButton, in: main.window)
        // A symbol's own margins move its button by a fraction of a point.
        #expect(abs(panelPlaces[0].midX - mainPlaces[0].midX) <= 0.5)
        #expect(abs(panelPlaces[0].midY - mainPlaces[0].midY) <= 0.5)
        #expect(Array(panelPlaces.dropFirst()) == Array(mainPlaces.dropFirst()))
        #expect(panelPlaces.last?.height == 39)
        #expect(controller.panel.titleVisibility == .hidden)
        #expect(bar.titleLabel.stringValue == "New Note")
        #expect(CaptureTitleBarView(coder: NSCoder()) == nil)
        #expect(WindowTitleBarView(coder: NSCoder()) == nil)
    }

    @Test func theDraftIsOnThePaperOfNotes() {
        let controller = self.make()
        controller.apply(PaperSettings(isWholeWindow: false, page: .ivory, titleBar: .gray))
        #expect(controller.textView.backgroundColor == PaperTone.ivory.page)
        #expect(controller.header.tone == .ivory)
        #expect(controller.panel.titleBar.tone == .gray)
        #expect(controller.panel.backgroundColor == PaperTone.gray.titleBar)
        controller.apply(PaperSettings())
        #expect(controller.panel.titleBar.tone == .white)
        #expect(controller.panel.backgroundColor == PaperTone.white.titleBar)
    }

    @Test func savingWritesClearsAndHides() async {
        let controller = self.make()
        var saved: [CaptureDraft] = []
        controller.onSave = { draft in
            saved.append(draft)
            return true
        }
        controller.show()
        controller.titleView.show("Einkauf")
        controller.textView.string = "Milch"
        controller.panel.onSave()
        await controller.saveTask?.value
        #expect(saved.map(\.title) == ["Einkauf"])
        #expect(controller.textView.string == "")
        #expect(controller.titleView.title == "")
        #expect(controller.panel.isVisible == false)
    }

    @Test func theShortcutsGoAboveOrBelowTheTextOrAway() async throws {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.show()
        let content = try #require(controller.panel.contentView)
        let scrollView = try #require(controller.textView.enclosingScrollView)
        func frames() -> (hint: NSRect, text: NSRect) {
            content.layoutSubtreeIfNeeded()
            return (controller.hintLabel.convert(controller.hintLabel.bounds, to: content), scrollView.convert(scrollView.bounds, to: content))
        }
        let bottom = frames()
        #expect(bottom.hint.maxY <= bottom.text.minY)
        // The title bar and the draft's title and properties are above the text.
        let header = controller.header.frame.height + controller.panel.titleBar.frame.height
        #expect(controller.header.frame.height > 40)
        #expect(bottom.text.maxY == content.bounds.maxY - header)
        controller.show(hints: .top)
        let top = frames()
        #expect(top.hint.minY >= top.text.maxY + controller.header.frame.height)
        #expect(top.text.minY == 0)
        #expect(top.text.height == bottom.text.height)
        controller.show(hints: .hide)
        #expect(controller.hintLabel.window == nil)
        let whole = NSRect(x: 0, y: 0, width: content.bounds.width, height: content.bounds.height - header)
        #expect(frames().text == whole)
        // A failed save still says so.
        controller.textView.string = "Kept"
        controller.save()
        await controller.saveTask?.value
        #expect(controller.statusLabel.isHiddenOrHasHiddenAncestor == false)
        #expect(frames().text.minY > 0)
        controller.show()
        #expect(frames().text == whole)
        controller.show(hints: .bottom)
        #expect(frames().hint == bottom.hint)
    }

    @Test func emptyDraftsAreNotSaved() {
        let controller = self.make()
        var calls = 0
        controller.onSave = { _ in
            calls += 1
            return true
        }
        controller.textView.string = "  \n"
        controller.save()
        #expect(controller.saveTask == nil)
        #expect(calls == 0)
    }

    @Test func defaultSaveFails() async {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.show()
        controller.textView.string = "Kept"
        controller.save()
        await controller.saveTask?.value
        #expect(controller.statusLabel.stringValue.isEmpty == false)
        #expect(controller.panel.isVisible == true)
        #expect(controller.textView.string == "Kept")
        controller.show()
        #expect(controller.statusLabel.stringValue.isEmpty == true)
    }

    @Test func aSecondSaveWaitsForTheFirst() async {
        let controller = self.make()
        var calls = 0
        var release: CheckedContinuation<Void, Never>?
        controller.onSave = { _ in
            calls += 1
            await withCheckedContinuation { release = $0 }
            return true
        }
        controller.textView.string = "Once"
        controller.save()
        let first = controller.saveTask
        controller.save()
        #expect(await waitUntil { release != nil })
        release?.resume()
        await first?.value
        #expect(calls == 1)
    }

    /// A panel with a draft whose save waits until `end` tells how it went.
    func makeSaving() async throws -> (controller: CaptureController, end: (Bool) async -> Void) {
        let controller = self.make()
        var pending: CheckedContinuation<Bool, Never>?
        controller.onSave = { _ in
            return await withCheckedContinuation { pending = $0 }
        }
        controller.show()
        controller.titleView.show("Einkauf")
        controller.textView.string = "Milch"
        controller.set(Mention(kind: .tag, name: "kauf"), isOn: true)
        controller.panel.makeFirstResponder(controller.textView)
        controller.save()
        #expect(await waitUntil { pending != nil })
        return (
            controller,
            { isSaved in
                pending?.resume(returning: isSaved)
                await controller.saveTask?.value
            }
        )
    }

    static let savingDraft = CaptureDraft(title: "Einkauf", text: "Milch", mentions: [Mention(kind: .tag, name: "kauf")])

    @Test(arguments: [true, false])
    func aDraftCannotChangeWhileItIsSaved(isSaved: Bool) async throws {
        let (controller, end) = try await self.makeSaving()
        defer { controller.panel.orderOut(nil) }
        let atCaret = NSRange(location: NSNotFound, length: 0)
        controller.textView.insertText("!", replacementRange: atCaret)
        controller.titleView.textView.insertText("!", replacementRange: atCaret)
        controller.toggleList(.checkbox)
        controller.mentionBar.onRemove(Mention(kind: .tag, name: "kauf"))
        controller.cancel()
        #expect(controller.panel.isVisible == false)
        #expect(controller.draft == Self.savingDraft)
        await end(isSaved)
        #expect(controller.draft == (isSaved == true ? CaptureDraft() : Self.savingDraft))
        #expect(controller.panel.isVisible == false)
        // Afterwards typing works again.
        controller.show()
        controller.textView.insertText("Brot", replacementRange: NSRange(location: 0, length: 0))
        #expect(controller.draft.body.hasPrefix("Brot") == true)
    }

    @Test func aPanelOpenedWhileSavingStaysForTheNextNote() async throws {
        let (controller, end) = try await self.makeSaving()
        defer { controller.panel.orderOut(nil) }
        controller.cancel()
        controller.show()
        await end(true)
        #expect(controller.panel.isVisible == true)
        #expect(controller.draft == CaptureDraft())
    }

    @Test func textThatChangedDuringTheSaveIsNotCleared() async throws {
        let (controller, end) = try await self.makeSaving()
        defer { controller.panel.orderOut(nil) }
        controller.textView.string = "Milch und Brot"
        await end(true)
        #expect(controller.draft.body == "Milch und Brot")
        #expect(controller.panel.isVisible == true)
        #expect(controller.statusLabel.stringValue == "This note was saved without the latest changes.")
    }

    @Test func cancellingHidesAndKeepsTheDraft() {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.show()
        controller.textView.string = "Draft"
        controller.panel.onCancel()
        #expect(controller.panel.isVisible == false)
        controller.show()
        #expect(controller.textView.string == "Draft")
    }

    @Test func escapeInTheTextCancelsOtherCommandsPass() {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.show()
        #expect(controller.textView(controller.textView, doCommandBy: #selector(NSResponder.insertNewline(_:))) == false)
        #expect(controller.panel.isVisible == true)
        #expect(controller.textView(controller.textView, doCommandBy: #selector(NSResponder.cancelOperation(_:))) == true)
        #expect(controller.panel.isVisible == false)
    }

    @Test func contextsAndTagsGoToTheBarAndTheDraft() async throws {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.mentionPicker.suggestions = { MentionSuggestions(contexts: ["Home"]) }
        controller.show()
        controller.panel.makeFirstResponder(controller.textView)
        let textView = controller.textView
        let undoManager = try #require(textView.undoManager)
        undoManager.groupsByEvent = false
        let type = { (text: String) in
            for character in text {
                undoManager.beginUndoGrouping()
                textView.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
                undoManager.endUndoGrouping()
            }
        }
        type("Milch @")
        await controller.mentionPicker.waitForNames()
        #expect(controller.mentionPicker.panel.isShown == true)
        // Escape closes the list first, then the panel.
        #expect(controller.textView(textView, doCommandBy: #selector(NSResponder.cancelOperation(_:))) == true)
        #expect(controller.mentionPicker.panel.isShown == false)
        #expect(controller.panel.isVisible == true)
        type("anna @")
        await controller.mentionPicker.waitForNames()
        undoManager.beginUndoGrouping()
        textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        undoManager.endUndoGrouping()
        #expect(textView.string == "Milch @anna ")
        #expect(controller.draft == CaptureDraft(text: "Milch @anna ", mentions: [Mention(kind: .context, name: "Home")]))
        #expect(controller.mentionBar.mentions.map(\.mention.name) == ["Home"])
        undoManager.undo()
        #expect(textView.string == "Milch @anna @")
        #expect(controller.mentions.isEmpty == true)
        undoManager.redo()
        #expect(controller.mentions.count == 1)
        undoManager.beginUndoGrouping()
        controller.set(Mention(kind: .context, name: "HOME"), isOn: true)
        #expect(controller.mentions.count == 1)
        try #require(controller.mentionBar.chips.first).removeButton.performClick(nil)
        undoManager.endUndoGrouping()
        #expect(controller.mentionBar.isHidden == true)
        // Saving takes a name that is still being typed along, and starts over without any.
        var saved: [CaptureDraft] = []
        controller.onSave = { draft in
            saved.append(draft)
            return true
        }
        type("#neu")
        undoManager.beginUndoGrouping()
        controller.save()
        undoManager.endUndoGrouping()
        await controller.saveTask?.value
        #expect(saved == [CaptureDraft(text: "Milch @anna", mentions: [Mention(kind: .tag, name: "neu")])])
        #expect(controller.mentions.isEmpty == true)
        #expect(controller.mentionBar.isHidden == true)
    }

    func type(_ text: String, in controller: CaptureController) {
        controller.textView.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    func attribute<Value>(_ key: NSAttributedString.Key, at location: Int, in controller: CaptureController) -> Value? {
        return controller.textView.textStorage?.attribute(key, at: location, effectiveRange: nil) as? Value
    }

    @Test func aCompositionIsStyledWhenItEnds() {
        let controller = self.make()
        controller.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        controller.textDidChange(Notification(name: NSText.didChangeNotification))
        #expect(controller.textView.hasMarkedText() == true)
        controller.textView.unmarkText()
    }

    @Test func theTextLooksLikeANoteInTheEditor() throws {
        let controller = self.make()
        let settings = TypographySettings(readingFont: .charter, textSize: .large, lineSpacing: .loose, characterSpacing: .tight)
        let text = "Einkauf @Home\n\n* Liste\n- [ ] Milch\n- [X] Brot\n"
        #expect(controller.textView.typingAttributes[.font] as? NSFont == NoteStyler(settings: .standard).paragraphAttributes[.font] as? NSFont)
        self.type(text, in: controller)
        controller.apply(settings)
        #expect(controller.textView.textStorage?.looksLike(NoteStyler(settings: settings).styled(text)) == true)
        #expect(controller.textView.typingAttributes[.font] as? NSFont == self.attribute(.font, at: 0, in: controller))
    }

    @Test func theDraftHasTheColumnOfANote() {
        let controller = self.make()
        #expect(controller.textView.columnWidth == NoteStyler(settings: .standard).columnWidth)
        #expect(controller.header.inset == controller.textView.textContainerInset.width + 5)
        controller.toggleSource()
        #expect(controller.textView.columnWidth == nil)
        #expect(controller.header.inset == 13)
    }

    @Test func markersStayHiddenAtTheCaret() {
        let controller = self.make()
        self.type("/eins/\n\nzwei", in: controller)
        controller.textView.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(self.attribute(.foregroundColor, at: 0, in: controller) == NSColor.clear)
        controller.textView.setSelectedRange(NSRange(location: 6, length: 0))
        self.type("e", in: controller)
        #expect(controller.textView.string == "/einse/\n\nzwei")
    }

    @Test func commandPeriodSwitchesToTheSourceAndASaveBack() async {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.onSave = { _ in true }
        var source = SourceSettings(fontFamily: SourceSettings.systemMono)
        source.textSize = .large
        controller.apply(source: source)
        controller.show()
        self.type("Zu /eins/", in: controller)
        controller.textView.setSelectedRange(NSRange(location: 2, length: 0))
        controller.panel.onToggleSource()
        #expect(controller.panel.isShowingSource == true)
        #expect(controller.textView.string == "Zu /eins/")
        #expect(controller.textView.selectedRange() == NSRange(location: 2, length: 0))
        #expect(self.attribute(.font, at: 3, in: controller) == source.font)
        #expect(self.attribute(.foregroundColor, at: 3, in: controller) == NSColor.labelColor)
        // What is typed gets the source's look, and the source offers no contexts.
        self.type(" ", in: controller)
        self.type("@", in: controller)
        #expect(self.attribute(.font, at: 3, in: controller) == source.font)
        #expect(controller.mentionPicker.mention == nil)
        source.textSize = .small
        controller.apply(source: source)
        #expect(self.attribute(.font, at: 0, in: controller) == source.font)
        controller.toggleSource()
        #expect(controller.panel.isShowingSource == false)
        #expect(self.attribute(.font, at: 0, in: controller) != source.font)
        controller.toggleSource()
        controller.save()
        await controller.saveTask?.value
        #expect(controller.panel.isShowingSource == false)
        #expect(controller.textView.typingAttributes[.font] as? NSFont != source.font)
    }

    @Test func clickingACheckboxTicksItAndLinksOpen() {
        let controller = self.make()
        var opened: [String] = []
        controller.onOpenLink("ignored")
        controller.onOpenLink = { opened.append($0) }
        self.type("Einkauf\n- [ ] Milch", in: controller)
        #expect(self.attribute(.link, at: 11, in: controller) == NoteStyler.checkboxLink)
        #expect(controller.textView(controller.textView, clickedOnLink: NoteStyler.checkboxLink, at: 11) == true)
        #expect(controller.textView.string == "Einkauf\n- [X] Milch")
        #expect(controller.textView.selectedRange() == NSRange(location: 19, length: 0))
        #expect(controller.textView(controller.textView, clickedOnLink: NoteStyler.checkboxLink, at: 10) == true)
        #expect(controller.textView.string == "Einkauf\n- [ ] Milch")
        #expect(controller.textView(controller.textView, clickedOnLink: "https://example.com", at: 0) == true)
        #expect(opened == ["https://example.com"])
    }

    @Test func checklistToggleAddsAndRemovesThePrefix() {
        let controller = self.make()
        controller.textView.string = "Milch\nBrot"
        controller.textView.setSelectedRange(NSRange(location: 8, length: 0))
        controller.panel.onToggleList(.checkbox)
        #expect(controller.textView.string == "Milch\n- [ ] Brot")
        #expect(controller.textView.selectedRange() == NSRange(location: 14, length: 0))
        controller.toggleList(.checkbox)
        #expect(controller.textView.string == "Milch\nBrot")
        #expect(controller.textView.selectedRange() == NSRange(location: 8, length: 0))
    }

    @Test func checkedItemsLoseTheirPrefixAndTheCaretStaysOnTheLine() {
        let controller = self.make()
        controller.textView.string = "- [X] done"
        controller.textView.setSelectedRange(NSRange(location: 2, length: 0))
        controller.toggleList(.checkbox)
        #expect(controller.textView.string == "done")
        #expect(controller.textView.selectedRange() == NSRange(location: 0, length: 0))
        controller.toggleList(.item)
        #expect(controller.textView.string == "- done")
    }
}

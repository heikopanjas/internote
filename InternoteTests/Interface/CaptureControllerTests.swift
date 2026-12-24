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
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.show()
        #expect(controller.panel.isVisible == true)
        #expect(controller.panel.frame == NSRect(x: 320, y: 290, width: 560, height: 320))
        #expect(controller.panel.firstResponder === controller.textView)
        #expect(controller.textView.textLayoutManager != nil)
    }

    @Test func withoutAScreenThePanelKeepsItsFrame() {
        let controller = self.make(screen: nil)
        defer { controller.panel.orderOut(nil) }
        let frame = controller.panel.frame
        controller.show()
        #expect(controller.panel.frame == frame)
    }

    @Test func smallScreensShrinkThePanel() {
        #expect(CaptureController.frame(in: NSRect(x: 10, y: 20, width: 400, height: 200)) == NSRect(x: 10, y: 20, width: 400, height: 200))
    }

    @Test func draftReadsTheText() {
        let controller = self.make()
        controller.textView.string = "Einkauf\n- [ ] Milch"
        #expect(controller.draft.title == "Einkauf")
    }

    @Test func savingWritesClearsAndHides() async {
        let controller = self.make()
        var saved: [CaptureDraft] = []
        controller.onSave = { draft in
            saved.append(draft)
            return true
        }
        controller.show()
        controller.textView.string = "Einkauf"
        controller.panel.onSave()
        await controller.saveTask?.value
        #expect(saved.map(\.title) == ["Einkauf"])
        #expect(controller.textView.string == "")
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
        #expect(bottom.text.maxY == content.bounds.maxY)
        controller.show(hints: .top)
        let top = frames()
        #expect(top.hint.minY >= top.text.maxY)
        #expect(top.text.minY == 0)
        #expect(top.text.height == bottom.text.height)
        controller.show(hints: .hide)
        #expect(controller.hintLabel.window == nil)
        #expect(frames().text == content.bounds)
        // A failed save still says so.
        controller.textView.string = "Kept"
        controller.save()
        await controller.saveTask?.value
        #expect(controller.statusLabel.isHiddenOrHasHiddenAncestor == false)
        #expect(frames().text.minY > 0)
        controller.show()
        #expect(frames().text == content.bounds)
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

    @Test func mentionsAreOfferedAndColored() async {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.mentionPicker.suggestions = { MentionSuggestions(contexts: ["Home"]) }
        controller.show()
        for text in ["Milch ", "@"] {
            controller.textView.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        await controller.mentionPicker.loadTask?.value
        #expect(controller.mentionPicker.panel.isShown == true)
        // Escape closes the list first, then the panel.
        #expect(controller.textView(controller.textView, doCommandBy: #selector(NSResponder.cancelOperation(_:))) == true)
        #expect(controller.mentionPicker.panel.isShown == false)
        #expect(controller.panel.isVisible == true)
        controller.textView.insertText("Home da", replacementRange: NSRange(location: NSNotFound, length: 0))
        let storage = controller.textView.textStorage
        #expect(storage?.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? NSColor == .controlAccentColor)
        #expect(storage?.attribute(.foregroundColor, at: 12, effectiveRange: nil) as? NSColor == .labelColor)
        controller.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        controller.textDidChange(Notification(name: NSText.didChangeNotification))
        #expect(controller.textView.hasMarkedText() == true)
        controller.textView.unmarkText()
        controller.textView.insertText(" #", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(controller.mentionPicker.mention?.kind == .tag)
        controller.textDidEndEditing(Notification(name: NSText.didEndEditingNotification))
        #expect(controller.mentionPicker.mention == nil)
    }

    func type(_ text: String, in controller: CaptureController) {
        controller.textView.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    func attribute<Value>(_ key: NSAttributedString.Key, at location: Int, in controller: CaptureController) -> Value? {
        return controller.textView.textStorage?.attribute(key, at: location, effectiveRange: nil) as? Value
    }

    @Test func theTextLooksLikeANoteInTheEditor() throws {
        let controller = self.make()
        let settings = TypographySettings(readingFont: .charter, textSize: .large, lineSpacing: .loose, characterSpacing: .tight)
        let text = "Einkauf @Home\n\n* Liste\n- [ ] Milch\n- [X] Brot\n"
        #expect(controller.textView.typingAttributes[.font] as? NSFont == NoteStyler(theme: NotesTheme.make(from: .standard)).paragraphAttributes[.font] as? NSFont)
        self.type(text, in: controller)
        controller.apply(settings)
        #expect(controller.textView.textStorage?.isEqual(to: NoteStyler(theme: NotesTheme.make(from: settings)).styled(text)) == true)
        #expect(controller.textView.typingAttributes[.font] as? NSFont == self.attribute(.font, at: 0, in: controller))
    }

    @Test func markersShowOnTheCaretsLineOnly() {
        let controller = self.make()
        self.type("/eins/\n\nzwei", in: controller)
        #expect(self.attribute(.foregroundColor, at: 0, in: controller) == NSColor.clear)
        controller.textView.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(self.attribute(.foregroundColor, at: 0, in: controller) == NSColor.secondaryLabelColor)
        controller.textView.setSelectedRange(NSRange(location: 9, length: 0))
        #expect(self.attribute(.foregroundColor, at: 0, in: controller) == NSColor.clear)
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
        controller.panel.onToggleChecklist()
        #expect(controller.textView.string == "Milch\n- [ ] Brot")
        #expect(controller.textView.selectedRange() == NSRange(location: 14, length: 0))
        controller.toggleChecklist()
        #expect(controller.textView.string == "Milch\nBrot")
        #expect(controller.textView.selectedRange() == NSRange(location: 8, length: 0))
    }

    @Test func checkedItemsLoseTheirPrefixAndTheCaretStaysOnTheLine() {
        let controller = self.make()
        controller.textView.string = "- [X] done"
        controller.textView.setSelectedRange(NSRange(location: 2, length: 0))
        controller.toggleChecklist()
        #expect(controller.textView.string == "done")
        #expect(controller.textView.selectedRange() == NSRange(location: 0, length: 0))
    }
}

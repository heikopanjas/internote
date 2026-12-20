import AppKit
import Testing

@testable import Internote

@MainActor
struct CaptureControllerTests {
    let preferences = Preferences(store: KeyValueStoreDouble())
    let screen = NSRect(x: 0, y: 0, width: 1200, height: 900)

    func make(screen: NSRect? = NSRect(x: 0, y: 0, width: 1200, height: 900)) -> CaptureController {
        return CaptureController(preferences: self.preferences, screens: ScreenLocatorStub(visibleFrame: screen))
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

    @Test func suggestionsFillTheContextsAndCompleteTags() async {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.suggestions = { CaptureSuggestions(contexts: ["Arbeit", "Haushalt"], tags: ["einkauf", "Einladung", "work"]) }
        controller.show()
        await controller.suggestionTask?.value
        #expect(controller.contextBox.objectValues as? [String] == ["Arbeit", "Haushalt"])
        let completions = controller.tokenField(controller.tagField, completionsForSubstring: "EIN", indexOfToken: 0, indexOfSelectedItem: nil)
        #expect(completions as? [String] == ["einkauf", "Einladung"])
    }

    @Test func noSuggestionsByDefault() async {
        let controller = self.make()
        defer { controller.panel.orderOut(nil) }
        controller.show()
        await controller.suggestionTask?.value
        #expect(controller.contextBox.numberOfItems == 0)
        #expect(controller.tagSuggestions.isEmpty == true)
    }

    @Test func draftReadsTheFields() {
        let controller = self.make()
        controller.textView.string = "Einkauf\n- [ ] Milch"
        controller.contextBox.stringValue = "Haushalt"
        controller.tagField.objectValue = ["einkauf", "woche"]
        #expect(controller.draft.title == "Einkauf")
        #expect(controller.draft.context == "Haushalt")
        #expect(controller.draft.orgTags == ["einkauf", "woche"])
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
        controller.contextBox.stringValue = " Haushalt "
        controller.panel.onSave()
        await controller.saveTask?.value
        #expect(saved.map(\.title) == ["Einkauf"])
        #expect(controller.textView.string == "")
        #expect(controller.panel.isVisible == false)
        #expect(self.preferences.lastCaptureContext == "Haushalt")
        #expect(controller.contextBox.stringValue == "Haushalt")
    }

    @Test func savingToTheInboxRemembersNoContext() async {
        self.preferences.lastCaptureContext = "Alt"
        let controller = self.make()
        controller.onSave = { _ in true }
        controller.textView.string = "Idee"
        controller.contextBox.stringValue = ""
        controller.save()
        await controller.saveTask?.value
        #expect(self.preferences.lastCaptureContext == "")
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

    @Test func contextStartsAsTheDefaultElseTheLastOne() {
        self.preferences.lastCaptureContext = "Haushalt"
        #expect(self.make().contextBox.stringValue == "Haushalt")
        self.preferences.defaultCaptureContext = "Arbeit"
        let controller = self.make()
        #expect(controller.contextBox.stringValue == "Arbeit")
        defer { controller.panel.orderOut(nil) }
        controller.show(context: "Projekt")
        #expect(controller.contextBox.stringValue == "Projekt")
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

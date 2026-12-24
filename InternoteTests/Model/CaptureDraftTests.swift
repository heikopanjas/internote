import Testing

@testable import Internote

struct CaptureDraftTests {
    @Test func theTitleIsOneTrimmedLineAndTheTextStaysWhole() {
        let draft = CaptureDraft(title: "  Wochenendeinkauf\u{2028}Samstag ", text: "\n- [ ] Milch\n- [X] Brot\n\n")
        #expect(draft.title == "Wochenendeinkauf Samstag")
        #expect(draft.body == "- [ ] Milch\n- [X] Brot")
        #expect(draft.name == draft.title)
        #expect(draft.isEmpty == false)
    }

    @Test func lineSeparatorsFromShiftReturnBecomeNewlines() {
        #expect(CaptureDraft(text: "Text\u{2028}\u{2028}Text\u{2029}mehr").body == "Text\n\nText\nmehr")
    }

    @Test func checkboxesTypedWithOptionHeldAreCheckboxes() {
        #expect(CaptureDraft(text: "- [ ]\u{00A0}Milch").body == "- [ ] Milch")
    }

    @Test func withoutATitleTheFileIsNamedAfterTheFirstLine() {
        let draft = CaptureDraft(text: "Nur Text\nmehr")
        #expect(draft.title == "")
        #expect(draft.body == "Nur Text\nmehr")
        #expect(draft.name == "Nur Text")
        #expect(CaptureDraft(title: "Nur ein Titel").body == "")
        #expect(CaptureDraft(title: "Nur ein Titel").isEmpty == false)
    }

    @Test func blankDraftsAreEmpty() {
        #expect(CaptureDraft(title: " ", text: " \n\t\n").isEmpty == true)
        #expect(CaptureDraft().isEmpty == true)
    }
}

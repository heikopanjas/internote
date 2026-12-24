import Testing

@testable import Internote

struct CaptureDraftTests {
    @Test func firstLineWithTextIsTheTitle() {
        let draft = CaptureDraft(text: "\n  Wochenendeinkauf  \n\n- [ ] Milch\n- [X] Brot\n\n")
        #expect(draft.title == "Wochenendeinkauf")
        #expect(draft.body == "- [ ] Milch\n- [X] Brot")
        #expect(draft.isEmpty == false)
    }

    @Test func lineSeparatorsFromShiftReturnBecomeNewlines() {
        let draft = CaptureDraft(text: "Titel\u{2028}\u{2028}Text\u{2029}mehr")
        #expect(draft.title == "Titel")
        #expect(draft.body == "Text\nmehr")
    }

    @Test func checkboxesTypedWithOptionHeldAreCheckboxes() {
        let draft = CaptureDraft(text: "Einkauf\n- [ ]\u{00A0}Milch")
        #expect(draft.body == "- [ ] Milch")
    }

    @Test func singleLineHasNoBody() {
        let draft = CaptureDraft(text: "Only a title")
        #expect(draft.title == "Only a title")
        #expect(draft.body == "")
    }

    @Test func blankTextIsEmpty() {
        let draft = CaptureDraft(text: " \n\t\n")
        #expect(draft.isEmpty == true)
        #expect(draft.title == "")
        #expect(draft.body == "")
        #expect(CaptureDraft().isEmpty == true)
    }
}

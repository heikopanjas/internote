import Testing

@testable import Internote

struct CaptureDraftTests {
    @Test func firstLineWithTextIsTheTitle() {
        let draft = CaptureDraft(text: "\n  Wochenendeinkauf  \n\n- [ ] Milch\n- [X] Brot\n\n")
        #expect(draft.title == "Wochenendeinkauf")
        #expect(draft.body == "- [ ] Milch\n- [X] Brot")
        #expect(draft.isEmpty == false)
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

    @Test func contextIsTrimmedAndEmptyMeansInbox() {
        #expect(CaptureDraft(context: "  Haushalt ").trimmedContext == "Haushalt")
        #expect(CaptureDraft(context: "   ").trimmedContext == nil)
    }

    @Test func tagsBecomeValidOrgTags() {
        let draft = CaptureDraft(tags: [" einkauf ", "zum mitnehmen", "a:b", "", "Einkauf", "@home", "100%"])
        #expect(draft.orgTags == ["einkauf", "zum_mitnehmen", "a_b", "@home", "100%"])
    }
}

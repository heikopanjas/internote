import Foundation
import Testing

@testable import Internote

struct NoteTemplateTests {
    @Test func fullNoteHasThePlansShape() {
        let draft = CaptureDraft(text: "Wochenendeinkauf\n- [ ] Milch\n- [X] Brot\n- [ ] Kartoffeln, 2 kg", context: "Haushalt", tags: ["einkauf", "wochenende"])
        let text = NoteTemplate.text(id: "3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10", created: NoteFileNameTests.date, draft: draft, calendar: NoteFileNameTests.calendar)
        #expect(
            text == """
                :PROPERTIES:
                :ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10
                :CREATED:  [2026-12-20 Sun 15:27]
                :END:
                #+TITLE: Wochenendeinkauf
                #+CATEGORY: Haushalt
                #+FILETAGS: :einkauf:wochenende:

                - [ ] Milch
                - [X] Brot
                - [ ] Kartoffeln, 2 kg

                """)
    }

    @Test func emptyPartsAreLeftOut() {
        let text = NoteTemplate.text(id: "a", created: NoteFileNameTests.date, draft: CaptureDraft(text: "Title"), calendar: NoteFileNameTests.calendar)
        #expect(text == ":PROPERTIES:\n:ID:       a\n:CREATED:  [2026-12-20 Sun 15:27]\n:END:\n#+TITLE: Title\n")
    }

    @Test func timestampsNameTheWeekday() {
        let monday = NoteFileNameTests.calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9, minute: 5)) ?? Date()
        #expect(NoteTemplate.timestamp(monday, calendar: NoteFileNameTests.calendar) == "[2026-12-21 Mon 09:05]")
        #expect(NoteTemplate.timestamp(Date()).hasPrefix("[") == true)
        #expect(NoteTemplate.text(id: "a", created: Date(), draft: CaptureDraft(text: "T")).contains("#+TITLE: T") == true)
    }

    @Test func templateReadsBackAsTheSameNote() {
        let draft = CaptureDraft(text: "Einkauf\n- [ ] Milch", context: "Haushalt", tags: ["a"])
        #expect(OrgTimestamp.date(from: NoteTemplate.timestamp(NoteFileNameTests.date)) != nil)
        #expect(NoteTemplate.text(id: "x", created: NoteFileNameTests.date, draft: draft).hasSuffix("\n\n- [ ] Milch\n") == true)
    }
}

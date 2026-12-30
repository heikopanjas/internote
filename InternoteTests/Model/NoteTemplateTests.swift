import Foundation
import Testing

@testable import Internote

struct NoteTemplateTests {
    @Test func fullNoteHasThePlansShape() {
        let draft = CaptureDraft(
            title: "Wochenendeinkauf", text: "- [ ] Milch\n- [X] Brot\n- [ ] Kartoffeln, 2 kg",
            mentions: [Mention(kind: .tag, name: "einkauf"), Mention(kind: .context, name: "Haushalt")])
        let text = NoteTemplate.text(id: "3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10", created: NoteFileNameTests.date, draft: draft, timeZone: NoteFileNameTests.calendar.timeZone)
        #expect(
            text == """
                :PROPERTIES:
                :ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10
                :CREATED:  [2026-12-20 Sun 15:27]
                :END:
                #+TITLE: Wochenendeinkauf
                #+FILETAGS: :@Haushalt:einkauf:

                - [ ] Milch
                - [X] Brot
                - [ ] Kartoffeln, 2 kg

                """)
    }

    @Test func emptyPartsAreLeftOut() {
        let text = NoteTemplate.text(id: "a", created: NoteFileNameTests.date, draft: CaptureDraft(title: "Title"), timeZone: NoteFileNameTests.calendar.timeZone)
        #expect(text == ":PROPERTIES:\n:ID:       a\n:CREATED:  [2026-12-20 Sun 15:27]\n:END:\n#+TITLE: Title\n")
        let untitled = NoteTemplate.text(id: "a", created: NoteFileNameTests.date, draft: CaptureDraft(text: "Text"), timeZone: NoteFileNameTests.calendar.timeZone)
        #expect(untitled == ":PROPERTIES:\n:ID:       a\n:CREATED:  [2026-12-20 Sun 15:27]\n:END:\n\nText\n")
    }

    @Test func aDraftsSharingGoesBelowTheTitle() {
        let text = NoteTemplate.text(id: "a", created: NoteFileNameTests.date, draft: CaptureDraft(title: "T", sharing: .private), timeZone: NoteFileNameTests.calendar.timeZone)
        #expect(
            text
                == ":PROPERTIES:\n:ID:       a\n:CREATED:  [2026-12-20 Sun 15:27]\n:END:\n#+TITLE: T\n#+INTERNOTE_SHARING: private\n"
        )
        #expect(NoteSharing(source: text) == .private)
    }

    @Test func timestampsNameTheWeekday() {
        let monday = NoteFileNameTests.calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9, minute: 5)) ?? Date()
        #expect(NoteTemplate.timestamp(monday, timeZone: NoteFileNameTests.calendar.timeZone) == "[2026-12-21 Mon 09:05]")
        #expect(NoteTemplate.timestamp(Date()).hasPrefix("[") == true)
        #expect(NoteTemplate.text(id: "a", created: Date(), draft: CaptureDraft(title: "T")).contains("#+TITLE: T") == true)
    }

    @Test func templateReadsBackAsTheSameNote() {
        let draft = CaptureDraft(title: "Einkauf", text: "- [ ] Milch")
        #expect(OrgTimestamp.date(from: NoteTemplate.timestamp(NoteFileNameTests.date)) != nil)
        #expect(NoteTemplate.text(id: "x", created: NoteFileNameTests.date, draft: draft).hasSuffix("\n\n- [ ] Milch\n") == true)
    }
}

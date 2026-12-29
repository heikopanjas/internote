import AppKit
import Testing

@testable import Internote

@MainActor
struct SharingPopUpButtonTests {
    let button = SharingPopUpButton()

    @Test func everySharingHasALockOfItsOwn() {
        #expect(NoteSharing.allCases.map(\.symbolName) == ["lock.open", "lock.open.trianglebadge.exclamationmark", "lock"])
        #expect(self.button.itemArray.filter { $0.isSeparatorItem == false }.allSatisfy { $0.image != nil } == true)
    }

    @Test func itSaysWhatCounts() {
        #expect(self.button.accessibilityLabel() == "Sharing")
        #expect(self.button.titleOfSelectedItem == "Use Default (Protected)")
        self.button.standard = .public
        #expect(self.button.titleOfSelectedItem == "Use Default (Public)")
        self.button.own = .private
        #expect(self.button.titleOfSelectedItem == "Private")
        #expect(SharingPopUpButton(coder: NSCoder()) == nil)
    }

    @Test func aChoiceIsReportedAndShownOnceTheNoteHasIt() throws {
        self.button.onChoose(.public)
        var chosen: [NoteSharing?] = []
        self.button.onChoose = { chosen.append($0) }
        for title in ["Private", "Use Default (Protected)"] {
            let item = try #require(self.button.item(withTitle: title))
            self.button.select(item)
            NSApplication.shared.sendAction(try #require(item.action), to: item.target, from: item)
        }
        #expect(chosen == [.private, nil])
        #expect(self.button.titleOfSelectedItem == "Use Default (Protected)")
    }
}

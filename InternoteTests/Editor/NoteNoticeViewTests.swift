import AppKit
import Testing

@testable import Internote

@MainActor
struct NoteNoticeViewTests {
    @Test func aMessageGoesAwayByItself() async throws {
        let view = NoteNoticeView()
        var spoken: [String] = []
        view.announce = { spoken.append($0) }
        view.duration = .milliseconds(60)
        #expect(view.isHidden == true)
        view.show("Eins")
        try await Task.sleep(for: .milliseconds(30))
        // The next one stays for its own time.
        view.show("Zwei")
        #expect(view.isHidden == false)
        #expect(view.label.stringValue == "Zwei")
        #expect(view.hitTest(.zero) == nil)
        #expect(await waitUntil { view.isHidden == true })
        #expect(spoken == ["Eins", "Zwei"])
        #expect(NoteNoticeView(coder: NSCoder()) == nil)
    }

    /// The message is about the note that shows.
    @Test func anotherNoteTakesItAway() async throws {
        let base = try NoteTabsControllerTests()
        let first = try await base.write("a.org", "Eins\n")
        let second = try await base.write("b.org", "Zwei\n")
        await base.tabs.open(first).value
        let notice = try #require(base.tabs.activeEditor?.notice)
        notice.announce = { _ in }
        notice.show("Fort")
        #expect(notice.isHidden == false)
        await base.tabs.open(second).value
        #expect(notice.isHidden == true)
        await base.tabs.closeAll()
    }
}

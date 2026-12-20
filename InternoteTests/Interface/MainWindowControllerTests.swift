import AppKit
import Testing

@testable import Internote

@MainActor
struct MainWindowControllerTests {
    @Test func windowStartsHiddenAndResizable() {
        let controller = MainWindowController()
        #expect(controller.window.isVisible == false)
        #expect(controller.window.title == "Internote")
        #expect(controller.window.styleMask.contains(.resizable) == true)
        #expect(controller.window.contentMinSize == MainWindowController.minimumSize)
        #expect(controller.window.contentRect(forFrameRect: controller.window.frame).size == MainWindowController.initialSize)
    }

    /// The count follows the user's locale, so 1,000 may read 1.000.
    @Test(arguments: [(0, "notes"), (1, "note"), (1_000, "notes")])
    func subtitleCountsTheNotes(count: Int, noun: String) {
        let controller = MainWindowController()
        controller.showNoteCount(count)
        #expect(controller.window.subtitle == "\(count.formatted()) \(noun)")
    }

    @Test func closingTheWindowIsReported() {
        let controller = MainWindowController()
        var closed = 0
        controller.onClose = { closed += 1 }
        controller.show()
        controller.window.performClose(nil)
        #expect(closed == 1)
        #expect(controller.window.isVisible == false)
    }

    @Test func showOpensTheWindow() {
        let controller = MainWindowController()
        defer { controller.window.close() }
        controller.show()
        #expect(controller.window.isVisible == true)
    }
}

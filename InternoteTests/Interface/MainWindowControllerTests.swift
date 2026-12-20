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

    @Test func showOpensTheWindow() {
        let controller = MainWindowController()
        defer { controller.window.close() }
        controller.show()
        #expect(controller.window.isVisible == true)
    }
}

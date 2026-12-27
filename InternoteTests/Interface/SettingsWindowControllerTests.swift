import AppKit
import Testing

@testable import Internote

@MainActor
struct SettingsWindowControllerTests {
    let test: TestEnvironment

    init() throws {
        self.test = try TestEnvironment()
    }

    @Test func showRefreshesActivatesAndOpensTheWindow() throws {
        let general = self.test.makeGeneralSettings()
        let controller = SettingsWindowController(panes: [general], application: self.test.application)
        defer { controller.window.close() }
        _ = general.view
        try self.test.chooseNotesFolder("Later")
        controller.show()
        #expect(controller.window.isVisible == true)
        #expect(self.test.application.activationCount == 1)
        #expect(general.folderLabel.stringValue.hasSuffix("/Later") == true)
        #expect((controller.window.contentViewController as? NSTabViewController)?.tabViewItems.map(\.label) == ["General"])
        #expect(controller.window.styleMask == [.titled, .closable])
    }

    @Test func windowFitsTheSelectedPane() throws {
        let first = self.test.makeGeneralSettings()
        let second = self.test.makeGeneralSettings()
        let controller = SettingsWindowController(panes: [first, second], application: self.test.application)
        let tabs = try #require(controller.window.contentViewController as? NSTabViewController)
        tabs.selectedTabViewItemIndex = 1
        let expected = controller.window.frameRect(forContentRect: NSRect(origin: .zero, size: second.view.fittingSize)).size
        #expect(controller.window.frame.size == expected)
    }

    @Test func showOpensOnTheTabAskedForAndElseStaysOnTheLastOne() throws {
        let general = self.test.makeGeneralSettings()
        let about = AboutSettingsViewController(info: TestEnvironment.info, updater: self.test.updater, updatesEnabled: true)
        let controller = SettingsWindowController(panes: [general, about], application: self.test.application)
        defer { controller.window.close() }
        let tabs = try #require(controller.window.contentViewController as? NSTabViewController)
        controller.show(about)
        #expect(tabs.selectedTabViewItemIndex == 1)
        #expect(controller.window.title == "About")
        controller.show()
        #expect(tabs.selectedTabViewItemIndex == 1)
        controller.show(self.test.makeGeneralSettings())
        #expect(tabs.selectedTabViewItemIndex == 1)
    }

    @Test func fittingWithoutAWindowDoesNothing() {
        let tabs = SettingsTabViewController()
        tabs.fitWindow(to: self.test.makeGeneralSettings())
        #expect(tabs.view.window == nil)
    }
}

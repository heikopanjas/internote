import AppKit
import Testing

@testable import Internote

@MainActor
struct MainMenuTests {
    let host = MenuHostSpy()
    let actions = MenuActionsSpy()

    init() {
        MainMenu.install(in: self.host, actions: self.actions)
    }

    func item(_ title: String) -> NSMenuItem? {
        for menuItem in self.host.mainMenu?.items ?? [] {
            if let item = menuItem.submenu?.item(withTitle: title) {
                return item
            }
        }
        return nil
    }

    @Test func menusAreInTheStandardOrder() {
        #expect(self.host.mainMenu?.items.map(\.title) == ["Internote", "File", "Edit", "Format", "View", "Window", "Help"])
        #expect(self.host.windowsMenu?.title == "Window")
        #expect(self.host.helpMenu?.title == "Help")
    }

    @Test(arguments: [
        ("Settings…", ","), ("New Note", "n"), ("Save", "s"), ("Find…", "f"), ("Notes", "0"), ("Quit Internote", "q"), ("Close Tab", "w"),
        ("New Tab", "t"), ("Show Source", "."), ("Internote Help", "?"), ("Copy", "c"), ("Paste", "v"), ("Select All", "a"), ("Undo", "z"), ("Minimize", "m")
    ])
    func itemHasItsKeyEquivalent(title: String, key: String) throws {
        let item = try #require(self.item(title))
        #expect(item.keyEquivalent == key)
        #expect(item.keyEquivalentModifierMask == [.command])
    }

    @Test func tabsHaveTheirShortcuts() throws {
        #expect(try #require(self.item("Close Window")).keyEquivalentModifierMask == [.command, .shift])
        #expect(try #require(self.item("Close Window")).action == #selector(NSWindow.performClose(_:)))
        #expect(try #require(self.item("Close Tab")).action == #selector(AppMenuActions.closeTab(_:)))
        #expect(try #require(self.item("Close Tab")).target == nil)
        #expect(try #require(self.item("Show Next Tab")).keyEquivalentModifierMask == [.control])
        #expect(try #require(self.item("Show Previous Tab")).keyEquivalentModifierMask == [.control, .shift])
    }

    @Test func pasteAndMatchStyleUsesOptionShiftCommandV() throws {
        let item = try #require(self.item("Paste and Match Style"))
        #expect(item.keyEquivalentModifierMask == [.command, .option, .shift])
        #expect(item.action == #selector(NSTextView.pasteAsPlainText(_:)))
    }

    @Test(arguments: [
        ("Bold", "b", false), ("Italic", "i", false), ("Underline", "u", false), ("Strikethrough", "x", true),
        ("Code", "c", true), ("Show Sidebar", "b", true)
    ])
    func formatsAndTheSidebarHaveShortcuts(title: String, key: String, hasShift: Bool) throws {
        let item = try #require(self.item(title))
        #expect(item.keyEquivalent == key)
        #expect(item.keyEquivalentModifierMask == (hasShift == true ? [.command, .shift] : [.command]))
        #expect(item.target == nil)
        #expect(item.action == (title == "Show Sidebar" ? #selector(MainWindowController.showOrHideSidebar(_:)) : #selector(MarkupTextView.toggleFormat(_:))))
    }

    @Test(arguments: [("Back", "[", #selector(MainWindowController.goBack(_:))), ("Forward", "]", #selector(MainWindowController.goForward(_:)))])
    func theHistoryIsInTheViewMenu(title: String, key: String, action: Selector) throws {
        let item = try #require(self.item(title))
        #expect(item.menu?.title == "View")
        #expect(item.keyEquivalent == key)
        #expect(item.keyEquivalentModifierMask == [.command])
        // On keyboards where these keys can't be typed, such as the German one, macOS chooses others.
        #expect(item.allowsAutomaticKeyEquivalentLocalization == true)
        #expect(item.target == nil)
        #expect(item.action == action)
    }

    @Test(arguments: [("List Item", ListItemEdit.Kind.item, NSEvent.ModifierFlags.option), ("Checkbox", .checkbox, .shift)])
    func listsAreInTheFormatMenu(title: String, kind: ListItemEdit.Kind, modifier: NSEvent.ModifierFlags) throws {
        let item = try #require(self.item(title))
        #expect(item.menu?.title == "Format")
        #expect(item.keyEquivalent == "l")
        #expect(item.keyEquivalentModifierMask == [.command, modifier])
        #expect(item.representedObject as? ListItemEdit.Kind == kind)
        #expect(item.target == nil)
        #expect(item.action == #selector(MarkupTextView.toggleList(_:)))
    }

    @Test func linksAreInTheFormatMenu() throws {
        let item = try #require(self.item("Link…"))
        #expect(item.menu?.title == "Format")
        #expect(item.keyEquivalent == "l")
        #expect(item.keyEquivalentModifierMask == [.command])
        #expect(item.target == nil)
        #expect(item.action == #selector(MarkupTextView.insertLink(_:)))
    }

    @Test func propertiesAreInTheFileMenu() throws {
        let item = try #require(self.item("Properties…"))
        #expect(item.keyEquivalent == "p")
        #expect(item.keyEquivalentModifierMask == [.command, .shift])
        #expect(item.target == nil)
        #expect(item.action == #selector(MainWindowController.toggleProperties(_:)))
    }

    @Test func printingIsInTheFileMenu() throws {
        let print = try #require(self.item("Print…"))
        #expect(print.keyEquivalent == "p")
        #expect(print.keyEquivalentModifierMask == [.command])
        #expect(print.action == #selector(MainWindowController.printNote(_:)))
        #expect(try #require(self.item("Export as PDF…")).action == #selector(MainWindowController.exportNote(_:)))
        #expect(print.target == nil)
    }

    @Test func sharingIsInTheFileMenu() throws {
        let items = try #require(self.item("Sharing")?.submenu?.items)
        #expect(items.map(\.title) == ["Public", "Protected", "Private", "", "Use Default"])
        #expect(items.map(\.sharing) == [.public, .protected, .private, nil, nil])
        #expect(items.filter { $0.isSeparatorItem == false }.allSatisfy { $0.target == nil && $0.action == #selector(MainWindowController.setSharing(_:)) } == true)
    }

    @Test func appActionsTargetTheDelegate() throws {
        for title in [
            "About Internote", "Check for Updates…", "Settings…", "New Note", "Save", "Find…", "Structured Query…", "AI Query…", "Notes", "Internote Help", "Create Practice Note"
        ] {
            let item = try #require(self.item(title))
            #expect(item.target === self.actions)
            _ = NSApplication.shared.sendAction(try #require(item.action), to: item.target, from: item)
        }
        #expect(self.actions.checkForUpdatesCount == 1)
        #expect(self.actions.showManualCount == 1)
        #expect(self.actions.createPracticeNoteCount == 1)
        #expect(self.actions.showSettingsCount == 1)
        #expect(self.actions.showAboutCount == 1)
        #expect(self.actions.newNoteCount == 1)
        #expect(self.actions.saveCount == 1)
        #expect(self.actions.findCount == 1)
        #expect(self.actions.queryCount == 1)
        #expect(self.actions.aiQueryCount == 1)
        #expect(self.item("AI Query…")?.keyEquivalent == "i")
        #expect(self.item("AI Query…")?.keyEquivalentModifierMask == [.command, .shift])
        #expect(self.item("Structured Query…")?.keyEquivalent == "f")
        #expect(self.item("Structured Query…")?.keyEquivalentModifierMask == [.command, .shift])
        #expect(self.actions.showMainWindowCount == 1)
    }

    @Test func standardActionsGoToTheResponderChain() throws {
        let quit = try #require(self.item("Quit Internote"))
        #expect(quit.target == nil)
        #expect(quit.action == #selector(NSApplication.terminate(_:)))
    }
}

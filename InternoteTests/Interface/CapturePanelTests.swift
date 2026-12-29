import AppKit
import Testing

@testable import Internote

@MainActor
struct CapturePanelTests {
    let panel = CapturePanel()

    func key(_ characters: String, modifiers: NSEvent.ModifierFlags = .command, type: NSEvent.EventType = .keyDown) throws -> NSEvent {
        return try #require(
            NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0))
    }

    @Test func panelFloatsOnEverySpaceWithoutActivatingTheApp() {
        #expect(self.panel.styleMask.contains(.nonactivatingPanel) == true)
        #expect(self.panel.level == .floating)
        #expect(self.panel.collectionBehavior.contains(.canJoinAllSpaces) == true)
        #expect(self.panel.collectionBehavior.contains(.fullScreenAuxiliary) == true)
        #expect(self.panel.canBecomeKey == true)
        #expect(self.panel.hidesOnDeactivate == false)
        #expect(self.panel.contentRect(forFrameRect: self.panel.frame).size == CapturePanel.size)
        #expect(self.panel.title == "New Note")
    }

    @Test func commandKeysSaveAndToggle() throws {
        var saves = 0
        var toggles: [ListItemEdit.Kind] = []
        var sources = 0
        self.panel.onSave = { saves += 1 }
        self.panel.onToggleList = { toggles.append($0) }
        self.panel.onToggleSource = { sources += 1 }
        #expect(self.panel.performKeyEquivalent(with: try self.key("\r")) == true)
        #expect(self.panel.performKeyEquivalent(with: try self.key("\u{3}")) == true)
        var links = 0
        self.panel.onInsertLink()
        self.panel.onInsertLink = { links += 1 }
        #expect(self.panel.performKeyEquivalent(with: try self.key("l")) == true)
        #expect(links == 1)
        // With Shift the character is a capital letter.
        #expect(self.panel.performKeyEquivalent(with: try self.key("L", modifiers: [.command, .shift])) == true)
        #expect(self.panel.performKeyEquivalent(with: try self.key("l", modifiers: [.command, .option])) == true)
        #expect(saves == 2)
        #expect(toggles == [.checkbox, .item])
        #expect(self.panel.performKeyEquivalent(with: try self.key(".")) == true)
        #expect(sources == 1)
    }

    @Test func showSourceInTheMenuReachesThePanel() {
        var sources = 0
        self.panel.onToggleSource = { sources += 1 }
        let item = NSMenuItem(title: "Show Source", action: #selector(MainWindowController.toggleSource(_:)), keyEquivalent: ".")
        #expect(self.panel.responds(to: item.action) == true)
        #expect(self.panel.validateMenuItem(item) == true)
        #expect(item.title == "Show Source")
        self.panel.isShowingSource = true
        #expect(self.panel.validateMenuItem(item) == true)
        #expect(item.title == "Hide Source")
        self.panel.toggleSource(item)
        #expect(sources == 1)
        let other = NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "")
        _ = self.panel.validateMenuItem(other)
        #expect(other.title == "Close")
    }

    @Test func sharingInTheMenuReachesThePanel() throws {
        var chosen: [NoteSharing?] = []
        self.panel.onSetSharing = { chosen.append($0) }
        let items = NoteSharing.menuItems(target: nil, action: #selector(MainWindowController.setSharing(_:))).filter { $0.isSeparatorItem == false }
        #expect(self.panel.responds(to: items[0].action) == true)
        self.panel.sharing = .protected
        #expect(items.allSatisfy(self.panel.validateMenuItem) == true)
        #expect(items.map(\.state) == [.off, .on, .off, .off])
        self.panel.sharing = nil
        #expect(items.allSatisfy(self.panel.validateMenuItem) == true)
        #expect(items.map(\.state) == [.off, .off, .off, .on])
        for item in items {
            self.panel.setSharing(item)
        }
        #expect(chosen == [.public, .protected, .private, nil])
    }

    /// They would print the main window's note.
    @Test func aDraftIsNotPrinted() {
        for item in [#selector(MainWindowController.printNote(_:)), #selector(MainWindowController.exportNote(_:))].map({ NSMenuItem(title: "", action: $0, keyEquivalent: "") }) {
            #expect(self.panel.responds(to: item.action) == true)
            #expect(self.panel.validateMenuItem(item) == false)
        }
        self.panel.printNote(nil)
        self.panel.exportNote(nil)
    }

    @Test func otherKeysPassThrough() throws {
        var calls = 0
        self.panel.onSave = { calls += 1 }
        self.panel.onToggleList = { _ in calls += 1 }
        #expect(self.panel.performKeyEquivalent(with: try self.key("q")) == false)
        #expect(self.panel.performKeyEquivalent(with: try self.key("\r", modifiers: [.command, .shift])) == false)
        #expect(self.panel.performKeyEquivalent(with: try self.key("\r", type: .keyUp)) == false)
        #expect(calls == 0)
    }

    @Test func escapeAndTheCloseButtonCancel() {
        var cancels = 0
        self.panel.onCancel = { cancels += 1 }
        self.panel.cancelOperation(nil)
        self.panel.performClose(nil)
        #expect(cancels == 2)
    }

    /// AppKit puts the window buttons back whenever the panel gets or loses the keyboard. Called here, since tests may never get it.
    @Test func theWindowButtonsStayInPlace() throws {
        let button = try #require(self.panel.standardWindowButton(.closeButton))
        for change in [self.panel.becomeKey, self.panel.resignKey] {
            button.setFrameOrigin(.zero)
            change()
            #expect(button.frame.midX == WindowTitleBarView.windowButtonCenter)
        }
    }

    @Test func defaultCallbacksDoNothing() throws {
        _ = self.panel.performKeyEquivalent(with: try self.key("\r"))
        _ = self.panel.performKeyEquivalent(with: try self.key("l", modifiers: [.command, .option]))
        _ = self.panel.performKeyEquivalent(with: try self.key("."))
        self.panel.cancelOperation(nil)
        self.panel.toggleProperties(nil)
        self.panel.onBecomeKey()
    }
}

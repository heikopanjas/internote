import AppKit
import Testing

@testable import Internote

@MainActor
struct PopupPanelTests {
    let panel = FieldPopupPanel(title: "Test", symbol: "star", contentHeight: 30)

    func key(_ characters: String, modifiers: NSEvent.ModifierFlags) throws -> NSEvent {
        return try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0))
    }

    @Test func thePanelTakesTheKeyboardButLeavesTheMainWindowMain() {
        #expect(self.panel.canBecomeKey == true)
        #expect(self.panel.canBecomeMain == false)
        #expect(self.panel.title == "Test")
        #expect(self.panel.field.accessibilityLabel() == "Test")
        #expect(self.panel.editor.isAutomaticSpellingCorrectionEnabled == false)
    }

    func frame(contentHeight: CGFloat, under anchor: NSRect, over window: NSRect, in visibleFrame: NSRect?) -> NSRect {
        return PopupPanel.frame(
            width: FieldPopupPanel.width, headHeight: FieldPopupPanel.fieldHeight, contentHeight: contentHeight, under: anchor, over: window, in: visibleFrame)
    }

    @Test func itHangsUnderItsButtonAlongTheWindow() {
        let screen = NSRect(x: 0, y: 0, width: 1_400, height: 1_000)
        let window = NSRect(x: 200, y: 100, width: 1_000, height: 800)
        let button = NSRect(x: 317, y: 866, width: 28, height: 28)
        let small = self.frame(contentHeight: 30, under: button, over: window, in: screen)
        #expect(small == NSRect(x: 212, y: 784, width: 840, height: 82))
        #expect(self.frame(contentHeight: 400, under: button, over: window, in: screen).maxY == button.minY)
        #expect(self.frame(contentHeight: 30, under: button, over: window, in: nil) == small)
        // Near an edge of the screen it moves inside, and without room below it gets less high.
        #expect(self.frame(contentHeight: 30, under: button, over: window.offsetBy(dx: 900, dy: 0), in: screen).maxX == 1_400)
        #expect(self.frame(contentHeight: 30, under: button, over: window.offsetBy(dx: -900, dy: 0), in: screen).minX == 0)
        let low = self.frame(contentHeight: 400, under: NSRect(x: 317, y: 300, width: 28, height: 28), over: window, in: screen)
        #expect(low == NSRect(x: 212, y: 0, width: 840, height: 300))
    }

    /// Whether the panel covers a point, measured from the top left.
    func isCovered(_ x: CGFloat, _ y: CGFloat, arrowAt tip: CGFloat) throws -> Bool {
        let size = NSSize(width: FieldPopupPanel.width, height: 200)
        let data = try #require(PopupPanel.mask(size: size, arrowAt: tip).tiffRepresentation)
        let bitmap = try #require(NSBitmapImageRep(data: data))
        let scale = CGFloat(bitmap.pixelsWide) / size.width
        return (bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.alphaComponent ?? 0) > 0.5
    }

    @Test func itsTrianglePointsAtTheButton() throws {
        #expect(try self.isCovered(119, 2, arrowAt: 119) == true)
        #expect(try self.isCovered(105, 2, arrowAt: 119) == false)
        #expect(try self.isCovered(133, 2, arrowAt: 119) == false)
        #expect(try self.isCovered(600, 6, arrowAt: 119) == false)
        #expect(try self.isCovered(600, 14, arrowAt: 119) == true)
        #expect(try self.isCovered(0, 13, arrowAt: 119) == false)
        // It never leaves the straight part of the edge.
        #expect(try self.isCovered(25, 2, arrowAt: -50) == true)
        #expect(try self.isCovered(815, 2, arrowAt: 2_000) == true)
    }

    @Test func itOpensUnderAViewWithItsTextSelected() throws {
        // On the screen before the panel opens, as in the app, and small enough for that of a CI runner, or the system would move it.
        let window = NSWindow(contentRect: NSRect(x: 50, y: 100, width: 900, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFront(nil)
        defer { window.close() }
        let button = NSView(frame: NSRect(x: 100, y: 460, width: 28, height: 28))
        try #require(window.contentView).addSubview(button)
        self.panel.contentHeight = 60
        let fixedHeight = PopupPanel.arrowSize.height + FieldPopupPanel.fieldHeight
        #expect(self.panel.frame.height == fixedHeight + 30)
        self.panel.field.stringValue = "milk"
        self.panel.show(over: window, under: button)
        #expect(self.panel.isShown == true)
        #expect(self.panel.parent === window)
        #expect(self.panel.firstResponder === self.panel.editor)
        #expect(self.panel.editor.selectedRange() == NSRange(location: 0, length: 4))
        #expect(self.panel.frame.height == fixedHeight + 60)
        let top = self.panel.frame.maxY
        #expect(top == window.convertToScreen(button.frame).minY)
        self.panel.contentHeight = 100
        #expect(self.panel.frame.maxY == top)
        button.setFrameOrigin(NSPoint(x: 100, y: 400))
        self.panel.place()
        #expect(self.panel.frame.maxY == top - 60)
        self.panel.dismiss()
        #expect(self.panel.isShown == false)
        #expect(self.panel.isVisible == false)
    }

    /// At a place in the text, on the side with enough room.
    @Test func itStandsAboveAPlaceWithoutRoomBelow() throws {
        let screen = NSRect(x: 0, y: 0, width: 1_400, height: 1_000)
        let window = NSRect(x: 200, y: 100, width: 1_000, height: 800)
        let caret = NSRect(x: 500, y: 200, width: 0, height: 20)
        let above = PopupPanel.frame(width: 840, headHeight: 40, contentHeight: 100, under: caret, over: window, in: screen, isAbove: true)
        #expect(above == NSRect(x: 212, y: 220, width: 840, height: 152))
        #expect(PopupPanel.frame(width: 840, headHeight: 40, contentHeight: 2_000, under: caret, over: window, in: screen, isAbove: true).maxY == 1_000)
        // The triangle is at the bottom then.
        let mask = try #require(PopupPanel.mask(size: NSSize(width: 840, height: 200), arrowAt: 119, isAbove: true).tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        let scale = CGFloat(mask.pixelsWide) / 840
        #expect((mask.colorAt(x: Int(119 * scale), y: Int(198 * scale))?.alphaComponent ?? 0) > 0.5)
        #expect((mask.colorAt(x: Int(600 * scale), y: Int(196 * scale))?.alphaComponent ?? 1) < 0.5)
        let parent = NSWindow(contentRect: NSScreen.testFrame, styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.orderFront(nil)
        defer { parent.close() }
        let visible = try #require(parent.screen?.visibleFrame)
        self.panel.show(over: parent, at: { NSRect(x: visible.midX, y: visible.maxY - 60, width: 0, height: 20) }, needing: 300)
        #expect(self.panel.isAbove == false)
        #expect(self.panel.firstResponder === self.panel.editor)
        self.panel.dismiss()
        self.panel.show(over: parent, at: { NSRect(x: visible.midX, y: visible.minY + 40, width: 0, height: 20) }, needing: 300)
        #expect(self.panel.isAbove == true)
        #expect(self.panel.frame.minY == visible.minY + 60)
        self.panel.layoutIfNeeded()
        #expect(self.panel.content.frame.minY == PopupPanel.arrowSize.height)
        // The field on top stays where it is when there is less to show.
        self.panel.contentHeight = 120
        let top = self.panel.frame.maxY
        self.panel.contentHeight = 60
        #expect(self.panel.frame.maxY == top)
        self.panel.dismiss()
        // Under a button it is below again.
        let button = NSView(frame: NSRect(x: 100, y: 100, width: 28, height: 28))
        parent.contentView?.addSubview(button)
        self.panel.show(over: parent, under: button)
        #expect(self.panel.isAbove == false)
        self.panel.dismiss()
        // Without a place it stays where it is.
        self.panel.show(over: parent, at: { nil }, needing: 300)
        #expect(self.panel.isAbove == false)
        self.panel.dismiss()
    }

    @Test func commandReturnAndTheCommandsThatCloseIt() throws {
        var returns = 0
        var closes = 0
        self.panel.onCommandReturn = { returns += 1 }
        self.panel.onClose = { closes += 1 }
        #expect(self.panel.performKeyEquivalent(with: try self.key("\r", modifiers: .command)) == true)
        #expect(self.panel.performKeyEquivalent(with: try self.key("\u{3}", modifiers: [.command, .numericPad])) == true)
        #expect(self.panel.performKeyEquivalent(with: try self.key("\r", modifiers: [])) == false)
        #expect(self.panel.performKeyEquivalent(with: try self.key("l", modifiers: .command)) == false)
        #expect(returns == 2)
        self.panel.cancelOperation(nil)
        self.panel.performClose(nil)
        self.panel.closeTab(nil)
        #expect(closes == 3)
    }

    @Test func formatsDontReachTheNoteBehindIt() throws {
        let format = NSMenuItem(title: "Bold", action: #selector(MarkupTextView.toggleFormat(_:)), keyEquivalent: "b")
        #expect(self.panel.responds(to: format.action) == true)
        #expect(self.panel.validateMenuItem(format) == false)
        self.panel.toggleFormat(format)
        let list = NSMenuItem(title: "List Item", action: #selector(MarkupTextView.toggleList(_:)), keyEquivalent: "l")
        #expect(self.panel.validateMenuItem(list) == false)
        self.panel.toggleList(list)
        let link = NSMenuItem(title: "Link…", action: #selector(MarkupTextView.insertLink(_:)), keyEquivalent: "l")
        #expect(self.panel.validateMenuItem(link) == false)
        self.panel.insertLink(link)
        #expect(self.panel.validateMenuItem(NSMenuItem(title: "Close Tab", action: #selector(PopupPanel.closeTab(_:)), keyEquivalent: "w")) == true)
    }
}

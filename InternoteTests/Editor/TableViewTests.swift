import AppKit
import Testing

@testable import Internote

/// What the user does around drawn tables. `‸` is the caret, or both ends of the selection.
@MainActor
struct TableViewTests {
    nonisolated static let table = "| a | b |\n|---+---|\n| 1 | 2 |\n"
    static let none = NSRange(location: NSNotFound, length: 0)

    let base = MarkupTextViewTests()

    var view: MarkupTextView {
        return self.base.textView
    }

    func show(_ marked: String) throws {
        let parts = marked.components(separatedBy: "‸").map { ($0 as NSString).length }
        let storage = try #require(self.view.textStorage)
        storage.setAttributedString(NSAttributedString(string: marked.replacing("‸", with: "")))
        self.base.restyler.styler.style(storage)
        self.view.undoManager?.removeAllActions()
        self.view.setSelectedRange(NSRange(location: parts[0], length: parts.count > 2 ? parts[1] : 0))
    }

    var state: String {
        let range = self.view.selectedRange()
        let text = NSMutableString(string: self.view.string)
        if range.length > 0 {
            text.insert("‸", at: range.upperBound)
        }
        text.insert("‸", at: range.location)
        return text as String
    }

    /// Whether the line at a location shows drawn.
    func isDrawn(at location: Int = 0) throws -> Bool {
        let storage = try #require(self.view.textContentStorage)
        let text = try #require(self.view.textStorage)
        let line = text.mutableString.paragraphRange(for: NSRange(location: location, length: 0))
        let shown = self.view.textContentStorage(storage, textParagraphWith: line)?.attributedString
        #expect(shown == nil || shown?.length == line.length)
        return shown?.attribute(.attachment, at: 0, effectiveRange: nil) is TableRowAttachment
    }

    // MARK: - Moving and selecting

    @Test(arguments: [
        ("x‸\n\(Self.table)y", "moveRight:", "x\n‸\(Self.table)‸y"), ("x‸\n\(Self.table)y", "moveDown:", "x\n‸\(Self.table)‸y"),
        ("x\n\(Self.table)‸y", "moveLeft:", "x\n‸\(Self.table)‸y"), ("x\n\(Self.table)‸y", "moveUp:", "x\n‸\(Self.table)‸y"),
        ("x\n‸\(Self.table)‸y", "moveRight:", "x\n\(Self.table)‸y"), ("x\n‸\(Self.table)‸y", "moveDown:", "x\n\(Self.table)‸y"),
        ("x\n‸\(Self.table)‸y", "moveForward:", "x\n\(Self.table)‸y"), ("x\n‸\(Self.table)‸y", "moveLeft:", "x‸\n\(Self.table)y"),
        ("x\n‸\(Self.table)‸y", "moveUp:", "x‸\n\(Self.table)y"), ("‸\(Self.table)‸y", "moveUp:", "‸\(Self.table)‸y"), ("‸| a |‸", "moveDown:", "‸| a |‸"),
        ("x‸\n‸\(Self.table)y", "moveDownAndModifySelection:", "x‸\n\(Self.table)‸y"), ("x\n\(Self.table)‸y", "moveUpAndModifySelection:", "x\n‸\(Self.table)‸y"),
        ("‸x\n\(Self.table)‸y", "moveUpAndModifySelection:", "‸x\n‸\(Self.table)y"), ("‸x‸\n\(Self.table)y", "moveRightAndModifySelection:", "‸x\n‸\(Self.table)y"),
        ("x\n‸\(Self.table)‸y", "insertTab:", "x\n‸\(Self.table)‸y")
    ])
    func arrowKeysTakeATableAsAWhole(before: String, command: String, after: String) throws {
        try self.show(before)
        self.view.doCommand(by: Selector(command))
        #expect(self.state == after)
    }

    @Test func noSelectionEndsInATable() throws {
        try self.show("x\n\(Self.table)y\n‸")
        let table = NSRange(location: 2, length: (Self.table as NSString).length)
        // A click, a double-click, and a drag from inside to outside.
        self.view.setSelectedRange(NSRange(location: 5, length: 0))
        #expect(self.view.selectedRange() == table)
        self.view.setSelectedRange(NSRange(location: table.upperBound, length: 0))
        self.view.setSelectedRange(NSRange(location: 15, length: 2))
        #expect(self.view.selectedRange() == table)
        self.view.setSelectedRange(NSRange(location: 0, length: 6))
        #expect(self.view.selectedRange() == NSRange(location: 0, length: table.upperBound))
        #expect(self.view.selectedTable == nil)
        // A double-click while more is selected.
        self.view.setSelectedRange(NSRange(location: 0, length: 35))
        self.view.setSelectedRange(NSRange(location: 15, length: 2))
        #expect(self.view.selectedRange() == table)
        // Another end that comes near takes the table along, and one that leaves leaves it out.
        self.view.setSelectedRange(NSRange(location: 34, length: 0))
        self.view.setSelectedRange(NSRange(location: 6, length: 28))
        #expect(self.view.selectedRange() == NSRange(location: 2, length: 32))
        self.view.setSelectedRange(NSRange(location: 6, length: 28))
        #expect(self.view.selectedRange() == NSRange(location: table.upperBound, length: 34 - table.upperBound))
        // The very end of a text belongs to a table that has no line after it.
        try self.show("x\n| a |‸")
        #expect(self.state == "x\n‸| a |‸")
    }

    @Test func aTableIsCopiedAndDeletedAsAWhole() throws {
        try self.show("x\n‸\(Self.table)‸y")
        #expect(self.view.selectedSource == Self.table)
        self.view.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
        #expect(self.state == "x\n‸y")
        self.view.undoManager?.undo()
        #expect(self.view.string == "x\n\(Self.table)y")
        #expect(try self.isDrawn(at: 2) == true)
    }

    // MARK: - Changing the text beside it

    @Test(arguments: [
        ("x\n\(Self.table)‸y", "deleteBackward:", "x\n‸\(Self.table)‸y"), ("x\n\(Self.table)‸y", "deleteWordBackward:", "x\n‸\(Self.table)‸y"),
        ("x‸\n\(Self.table)y", "deleteForward:", "x\n‸\(Self.table)‸y"), ("x\n‸\n\(Self.table)y", "deleteForward:", "x\n‸\(Self.table)‸y"),
        ("x‸y\n\(Self.table)", "deleteForward:", "x‸\n\(Self.table)"), ("x\n‸\(Self.table)‸y", "insertNewline:", "x\n\(Self.table)‸\ny"),
        ("x\n‸| a |‸", "insertNewline:", "x\n| a |\n‸"), ("‸\(Self.table)‸", "insertLineBreak:", "\(Self.table)‸\n")
    ])
    func nothingBreaksATableByAccident(before: String, command: String, after: String) throws {
        try self.show(before)
        self.view.doCommand(by: Selector(command))
        #expect(self.state == after)
    }

    @Test func typingGoesBelowASelectedTable() throws {
        try self.show("‸\(Self.table)‸y")
        self.base.type("neu")
        #expect(self.state == "\(Self.table)neu‸\ny")
        try self.show("‸| a |‸")
        self.view.insertText("neu", replacementRange: self.view.selectedRange())
        #expect(self.state == "| a |\nneu‸")
        // A composition, such as a dead key's, too.
        try self.show("‸\(Self.table)‸y")
        self.view.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: Self.none)
        #expect(self.view.string == "\(Self.table)´\ny")
        self.view.insertText("é", replacementRange: Self.none)
        #expect(self.state == "\(Self.table)é‸\ny")
    }

    // MARK: - Typing a table

    @Test func aTableStaysTextWhileItIsTyped() throws {
        try self.show("x\n‸\ny")
        self.base.type("| a | b")
        #expect(self.state == "x\n| a | b‸\ny")
        #expect(try self.isDrawn(at: 2) == false)
        self.view.doCommand(by: #selector(NSResponder.moveLeft(_:)))
        #expect(self.state == "x\n| a | ‸b\ny")
        self.view.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
        #expect(self.state == "x\n| a |‸b\ny")
        self.view.setSelectedRange(NSRange(location: 8, length: 0))
        self.view.insertText("\n", replacementRange: Self.none)
        #expect(try self.isDrawn(at: 2) == true)
        self.base.type("| c |")
        #expect(try self.isDrawn(at: 2) == false)
        self.view.doCommand(by: #selector(NSResponder.moveDown(_:)))
        #expect(try self.isDrawn(at: 2) == true)
        #expect(self.view.typedLines == nil)
        self.view.setSelectedRange(NSRange(location: 3, length: 0))
        #expect(self.state == "x\n‸| a |b\n| c |\n‸y")
    }

    @Test func aPastedTableIsDrawnAtOnce() throws {
        try self.show("x\n‸y")
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.panjas.internote.tests.table.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString(Self.table, forType: .string)
        #expect(self.view.readSelection(from: pasteboard, type: .string) == true)
        #expect(self.state == "x\n\(Self.table)‸y")
        #expect(try self.isDrawn(at: 2) == true)
        try self.show("‸")
        pasteboard.clearContents()
        pasteboard.setString("| a |", forType: .string)
        #expect(self.view.readSelection(from: pasteboard, type: .string) == true)
        #expect(self.state == "‸| a |‸")
        #expect(try self.isDrawn() == true)
    }

    @Test func undoWorksWhileATableIsTyped() throws {
        try self.show("‸\ny")
        self.base.type("| a |")
        self.view.undoManager?.undo()
        #expect(self.view.string == "\ny")
        self.view.undoManager?.redo()
        #expect(self.view.string == "| a |\ny")
        self.view.setSelectedRange(NSRange(location: 7, length: 0))
        #expect(self.view.typedLines == nil)
        #expect(try self.isDrawn() == true)
        // Nothing thinks that the text is still changing.
        self.view.setSelectedRange(NSRange(location: 3, length: 0))
        #expect(self.state == "‸| a |\n‸y")
    }

    // MARK: - Layout

    func height(at location: Int) throws -> CGFloat {
        let manager = try #require(self.view.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        let place = try #require(manager.location(manager.documentRange.location, offsetBy: location))
        return try #require(manager.textLayoutFragment(for: place)).layoutFragmentFrame.height
    }

    @Test func aTableFollowsTheWidth() throws {
        try self.show("| \(String(repeating: "wort ", count: 20))| b |\n\nx‸")
        let wide = try self.height(at: 0)
        self.view.setFrameSize(NSSize(width: 250, height: 300))
        let narrow = try self.height(at: 0)
        #expect(narrow > 1.5 * wide)
        self.view.setFrameSize(NSSize(width: 500, height: 300))
        #expect(try self.height(at: 0) == wide)
        self.view.columnWidth = 200
        #expect(try self.height(at: 0) > narrow)
    }

    @Test func aLongTableIsStyledAndLaidOutQuickly() throws {
        let rows = (0 ..< 500).map { "| Zeile \($0) | \($0),50 € | ein etwas längerer Text, der umbrochen wird, weil er nicht passt |\n" }.joined()
        let source = "| A | B | C |\n|---+---+---|\n\(rows)\nx"
        var fastest = Duration.seconds(60)
        for _ in 0 ..< 3 {
            fastest = min(
                fastest,
                try ContinuousClock().measure {
                    try self.show(source)
                    _ = try self.height(at: 0)
                })
        }
        // Leaves room for GitHub's runners, which can take 1.6 seconds.
        #expect(fastest < .seconds(3))
    }

    /// The pixels of the view that differ from its background, in columns of eight points.
    func ink(_ appearance: NSAppearance.Name) throws -> [Int] {
        self.base.window.appearance = NSAppearance(named: appearance)
        self.view.textLayoutManager?.textViewportLayoutController.layoutViewport()
        self.view.layoutSubtreeIfNeeded()
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 500, pixelsHigh: 300, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        self.view.cacheDisplay(in: self.view.bounds, to: bitmap)
        let background = try #require(bitmap.colorAt(x: 499, y: 299)).brightnessComponent
        return stride(from: 0, to: 500, by: 8).map { x in
            return (0 ..< 300).count { y in abs((bitmap.colorAt(x: x, y: y)?.brightnessComponent ?? background) - background) > 0.2 }
        }
    }

    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
    func rowsAndLinesAreDrawn(appearance: NSAppearance.Name) throws {
        try self.show("| Kopf | Zahl |\n|---+---|\n| Milch | 12 |\n| Brot | 3 |\n\nx‸")
        let ink = try self.ink(appearance)
        // The lines alone are in every column up to the table's end; nothing is right of it.
        let last = try #require(ink.lastIndex { $0 > 0 })
        #expect((8 ... 25).contains(last) == true)
        #expect(ink.dropFirst(2).prefix(last - 2).allSatisfy { $0 >= 2 } == true)
        #expect(ink.reduce(0, +) > 4 * last)
    }

    // MARK: - Links

    @Test func linksInCellsOpen() throws {
        final class Clicks: NSObject, NSTextViewDelegate {
            var links: [String] = []

            func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
                self.links.append(NoteStyler.destination(of: link))
                return true
            }
        }
        try self.show("x\n\n| a | b |\n|---+---|\n| c | siehe [[https://example.com][hier]] |\n\n‸")
        let clicks = Clicks()
        self.view.delegate = clicks
        let manager = try #require(self.view.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        var found: [NSPoint] = []
        for x in stride(from: CGFloat(0), to: 300, by: 3) {
            for y in stride(from: CGFloat(0), to: 300, by: 3) where self.view.tableLink(at: NSPoint(x: x, y: y)) != nil {
                found.append(NSPoint(x: x, y: y))
            }
        }
        let point = try #require(found.first)
        // One word of the text size, not the whole cell or row.
        let (left, right) = (found.map(\.x).min() ?? 0, found.map(\.x).max() ?? 0)
        let (top, bottom) = (found.map(\.y).min() ?? 0, found.map(\.y).max() ?? 0)
        #expect((15 ... 35).contains(right - left) == true)
        #expect((10 ... 25).contains(bottom - top) == true)
        for type in [NSEvent.EventType.mouseMoved, .leftMouseDown] {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: type, location: self.view.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: self.base.window.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 1))
            type == .mouseMoved ? self.view.mouseMoved(with: event) : self.view.mouseDown(with: event)
        }
        #expect(clicks.links == ["https://example.com"])
        #expect(self.view.tableLink(at: NSPoint(x: 1, y: 1)) == nil)
        self.view.delegate = self.base.restyler
    }
}

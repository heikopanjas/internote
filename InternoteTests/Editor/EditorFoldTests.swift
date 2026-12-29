import AppKit
import Testing

@testable import Internote

/// Folding in the editor, from the keyboard.
@MainActor
struct EditorFoldTests {
    static let body = "* A\na\n** A1\na1\n* B\nb\n* C\nc\n"

    let base: EditorKeyEventTests
    var textView: NoteTextView {
        return self.base.editor.textView
    }

    init() throws {
        self.base = try EditorKeyEventTests()
    }

    @discardableResult
    func open(_ body: String = Self.body) async throws -> URL {
        return try await self.base.open(EditorKeyEventTests.header + body)
    }

    func close() {
        self.base.window.orderOut(nil)
    }

    /// The lines that TextKit lays out, with `…` after a folded heading.
    var shown: String {
        var lines: [String] = []
        guard let manager = self.textView.textLayoutManager else {
            return ""
        }
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) { fragment in
            let start = manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location)
            let end = manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.endLocation)
            let line = (self.textView.string as NSString).substring(with: NSRange(location: start, length: end - start))
            lines.append(line.trimmingCharacters(in: .newlines) + (fragment is FoldedHeadingFragment ? "…" : ""))
            return true
        }
        return lines.joined(separator: "|")
    }

    func place(_ caret: String) throws {
        let parts = caret.components(separatedBy: "^")
        let range = (self.textView.string as NSString).range(of: parts.joined())
        try #require(range.location != NSNotFound)
        self.textView.setSelectedRange(NSRange(location: range.location + (parts[0] as NSString).length, length: 0))
    }

    func tab(shift: Bool = false) throws {
        try self.base.press(shift == true ? "\u{19}" : "\t", code: 48, modifiers: shift == true ? .shift : [])
    }

    func press(_ command: Selector) {
        self.textView.doCommand(by: command)
    }

    /// The library gets the change like a typed one, and it is one step to undo.
    @Test func aLineBecomesAnItemInTheFile() async throws {
        defer { self.close() }
        let url = try await self.open("Milch\nBrot\n")
        try self.place("Milch^")
        self.textView.makeLines(.checkbox)
        #expect(self.textView.string == "- [ ] Milch\nBrot\n")
        self.base.editor.noteUndoManager.undo()
        #expect(self.textView.string == "Milch\nBrot\n")
        self.textView.makeLines(.item)
        await self.base.library.saveAll()
        #expect(try String(contentsOf: url, encoding: .utf8).hasSuffix("#+TITLE: Notiz\n\n- Milch\nBrot\n") == true)
    }

    /// The text around the caret.
    var state: String {
        let text = NSMutableString(string: self.textView.string)
        let range = self.textView.selectedRange()
        if range.length > 0 {
            text.insert("^", at: range.upperBound)
        }
        text.insert("^", at: range.location)
        return text as String
    }

    @Test func tabOpensAndFoldsHeadings() async throws {
        let url = try await self.open()
        try self.place("* A^\n")
        try self.tab()
        #expect(self.shown == "* A…|* B|b|* C|c")
        try self.tab()
        #expect(self.shown == "* A|a|** A1…|* B|b|* C|c")
        try self.tab(shift: true)
        #expect(self.shown == "* A|a|** A1|a1|* B|b|* C|c")
        try self.tab(shift: true)
        #expect(self.shown == "* A…|* B|b|* C|c")
        #expect(self.textView.string == Self.body)
        #expect(self.base.session(url).hasSuffix(EditorKeyEventTests.header + Self.body) == true)
        #expect(self.base.editor.noteUndoManager.canUndo == false)
        self.close()
    }

    @Test func elsewhereTabDoesWhatItDid() async throws {
        try await self.open()
        try self.place("^b\n")
        try self.tab()
        #expect(self.textView.string.contains("* B\n\tb\n") == true)
        try self.tab(shift: true)
        #expect(self.base.window.firstResponder === self.base.editor.titleView.textView)
        self.close()
    }

    @Test func theCaretNeverHides() async throws {
        try await self.open()
        try self.place("* A^\n")
        try self.tab()
        self.press(#selector(NSResponder.moveRight(_:)))
        #expect(self.state.contains("* ^B") == true)
        self.press(#selector(NSResponder.moveLeft(_:)))
        #expect(self.state.hasPrefix("* A^\n") == true)
        self.press(#selector(NSResponder.moveDown(_:)))
        #expect(self.state.contains("* B^") == true)
        try self.place("* C^\n")
        try self.tab()
        self.press(#selector(NSResponder.moveToEndOfDocument(_:)))
        #expect(self.state.hasSuffix("* C^\nc\n") == true)
        try self.place("a^1\n")
        #expect(self.state.hasPrefix("* A^\n") == true)
        self.close()
    }

    @Test func aSelectionTakesAFoldAlong() async throws {
        try await self.open()
        try self.place("* A^\n")
        try self.tab()
        self.press(#selector(NSResponder.moveRightAndModifySelection(_:)))
        #expect(self.state.hasPrefix("* A^\na\n** A1\na1\n^* B") == true)
        self.press(#selector(NSResponder.moveLeftAndModifySelection(_:)))
        #expect(self.state.hasPrefix("* A^\n") == true)
        // The whole section goes, and comes back open.
        self.textView.setSelectedRange(NSRange(location: 2, length: 2))
        #expect(self.textView.selectedRange().length == 13)
        self.press(#selector(NSResponder.deleteBackward(_:)))
        #expect(self.textView.string == "* B\nb\n* C\nc\n")
        self.textView.undo(nil)
        #expect(self.textView.string == Self.body)
        #expect(self.shown == "* A|a|** A1|a1|* B|b|* C|c")
        self.textView.selectAll(nil)
        #expect(self.textView.selectedRange().length == (Self.body as NSString).length)
        self.close()
    }

    @Test(arguments: [#selector(NSResponder.deleteForward(_:)), #selector(NSResponder.deleteWordForward(_:))])
    func deletingIntoAFoldOpensItInstead(command: Selector) async throws {
        try await self.open()
        try self.place("* B^\n")
        try self.tab()
        self.press(command)
        #expect(self.textView.string == Self.body)
        #expect(self.shown == "* A|a|** A1|a1|* B|b|* C|c")
        self.press(command)
        #expect(self.textView.string != Self.body)
        self.close()
    }

    @Test func returnAfterAFoldedHeadingStartsAnother() async throws {
        try await self.open()
        try self.place("* A^\n")
        try self.tab()
        try self.base.press("\r", code: 36)
        #expect(self.state == "* A\na\n** A1\na1\n* ^\n* B\nb\n* C\nc\n")
        #expect(self.shown == "* A…|* |* B|b|* C|c")
        // Inside the title it splits the heading, whose rest would hide.
        self.textView.setSelectedRange(NSRange(location: 2, length: 0))
        self.textView.insertText("xy", replacementRange: NSRange(location: NSNotFound, length: 0))
        self.textView.setSelectedRange(NSRange(location: 3, length: 0))
        try self.base.press("\r", code: 36)
        #expect(self.shown.hasPrefix("* x|yA|a|") == true)
        self.close()
    }

    @Test func returnAfterTheLastHeadingEndsItsLastLine() async throws {
        try await self.open("** L\nlast")
        try self.place("** L^\n")
        try self.tab()
        try self.base.press("\r", code: 36)
        #expect(self.state == "** L\nlast\n** ^")
        #expect(self.shown == "** L…|** ")
        self.close()
    }

    @Test func foldsStayWhenHeadingsMoveAndOpenWhenTheirTextChanges() async throws {
        let url = try await self.open()
        try self.place("* A^\n")
        try self.tab()
        try self.base.pressOptionArrow(up: false)
        #expect(self.shown == "* B|b|* A…|* C|c")
        try self.base.press("\u{F703}", code: 124, modifiers: [.option, .function, .numericPad])
        #expect(self.shown == "* B|b|** A…|* C|c")
        try self.place("* C^\n")
        self.textView.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.shown == "* B|b|** A…|* C!|c")
        // As when Emacs or a ticked checkbox changes the file.
        let source = self.base.session(url) as NSString
        let place = (source.substring(to: source.range(of: "a1\n").location)).utf8.count
        _ = self.base.library.replace(place ..< place + 2, with: "new", in: url)
        self.base.editor.followSource()
        #expect(self.shown == "* B|b|** A|a|*** A1|new|* C!|c")
        self.close()
    }

    @Test func theSourceShowsWholeAndTheFoldsComeBack() async throws {
        try await self.open()
        try self.place("* A^\n")
        try self.tab()
        try self.place("* C^\n")
        try self.tab()
        self.base.editor.toggleSource()
        #expect(self.shown.contains("** A1|a1") == true)
        try self.place("* A^\n")
        try self.tab()
        #expect(self.textView.string.contains("* A\t\n") == true)
        // The note's first change brings its ID, which the source shows a moment later.
        #expect(await waitUntil { self.textView.string.contains(":ID:") } == true)
        try self.place("* A\t^\n")
        self.press(#selector(NSResponder.deleteBackward(_:)))
        try self.place("^a1\n")
        self.base.editor.toggleSource()
        // The caret's section is open.
        #expect(self.shown == "* A|a|** A1|a1|* B|b|* C…")
        #expect(self.state.contains("^a1\n") == true)
        await self.base.editor.show(nil).value
        #expect(self.textView.folds.isEmpty == true)
        self.close()
    }

    @Test func aClickOnTheBadgeOpensTheHeading() async throws {
        try await self.open()
        self.base.window.layoutIfNeeded()
        try self.place("* B^\n")
        try self.tab()
        #expect(self.shown == "* A|a|** A1|a1|* B…|* C|c")
        let manager = try #require(self.textView.textLayoutManager)
        var found: FoldedHeadingFragment?
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) { fragment in
            found = found ?? fragment as? FoldedHeadingFragment
            return true
        }
        let fragment = try #require(found)
        #expect(fragment.renderingSurfaceBounds.contains(fragment.badge) == true)
        // The badge is drawn after the heading, where an open one has nothing.
        let size = NSSize(width: 200, height: 60)
        let image = NSImage(size: size, flipped: true) { _ in
            NSGraphicsContext.current.map { fragment.draw(at: .zero, in: $0.cgContext) }
            return true
        }
        let data = try #require(image.tiffRepresentation)
        let bitmap = try #require(NSBitmapImageRep(data: data))
        let scale = CGFloat(bitmap.pixelsWide) / size.width
        #expect((bitmap.colorAt(x: Int(fragment.badge.midX * scale), y: Int(fragment.badge.midY * scale))?.alphaComponent ?? 0) > 0.3)
        #expect((bitmap.colorAt(x: Int((fragment.badge.maxX + 10) * scale), y: Int(fragment.badge.midY * scale))?.alphaComponent ?? 1) == 0)
        let badge = fragment.badge.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY)
        let origin = self.textView.textContainerOrigin
        #expect(self.textView.openFold(at: NSPoint(x: origin.x + 5, y: badge.midY + origin.y)) == false)
        #expect(self.textView.openFold(at: NSPoint(x: origin.x + 5, y: origin.y + 2)) == false)
        let point = NSPoint(x: badge.midX + origin.x, y: badge.midY + origin.y)
        let click = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: self.textView.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: self.base.window.windowNumber, context: nil,
                eventNumber: 1, clickCount: 1, pressure: 1))
        self.textView.mouseDown(with: click)
        #expect(self.shown == "* A|a|** A1|a1|* B|b|* C|c")
        #expect(self.textView.openFold(at: point) == false)
        self.close()
    }

    @Test func anAIQueryGetsTheSelectionOrTheNote() async throws {
        #expect(self.base.editor.aiSource == nil)
        let url = try await self.open()
        #expect(self.base.editor.aiSource == .note(url))
        self.textView.setSelectedRange((Self.body as NSString).range(of: "** A1\na1\n"))
        #expect(self.base.editor.aiSource == .selection("** A1\na1\n", of: Self.body, in: url))
        // White space is no selection, and what a folded heading hides is part of one.
        self.textView.setSelectedRange((Self.body as NSString).range(of: "\n"))
        #expect(self.base.editor.aiSource == .note(url))
        try self.place("* A^\n")
        try self.tab()
        self.textView.setSelectedRange(NSRange(location: 2, length: 2))
        #expect(self.base.editor.aiSource == .selection("* A\na\n** A1\na1\n", of: Self.body, in: url))
        self.close()
    }

    /// A few words go behind the caret, and anything with a structure below its line; always as one step to undo.
    @Test(arguments: [
        ("a^\n** A1", "zwei", "* A\na zwei^\n** A1", " "), ("a^\n** A1", "- x\n- y", "* A\na\n- x\n- y^\n** A1", ""), ("^a\n** A1", "* H", "* A\na\n* H^\n** A1", ""),
        ("c\n^", "- x", "c\n- x^", "")
    ])
    func anAnswerGoesIntoTheNote(caret: String, answer: String, result: String, space: String) async throws {
        try await self.open()
        try self.place(caret)
        let manager = self.base.editor.noteUndoManager
        manager.groupsByEvent = false
        manager.beginUndoGrouping()
        self.base.editor.insert(answer: space + answer)
        manager.endUndoGrouping()
        #expect(self.state.contains(result) == true, "\(self.state)")
        self.textView.undo(nil)
        #expect(self.textView.string == Self.body)
        self.close()
    }

    @Test func anAnswerKeepsTheSelectionAndOpensAFold() async throws {
        try await self.open()
        self.textView.setSelectedRange((Self.body as NSString).range(of: "a1"))
        self.base.editor.insert(answer: "- x\n- y")
        #expect(self.textView.string.contains("a1\n- x\n- y\n* B") == true)
        try self.place("* C^\n")
        try self.tab()
        self.base.editor.insert(answer: "- z\n- z")
        #expect(self.shown.hasSuffix("* C|- z|- z|c") == true)
        self.close()
    }

    @Test func theHeadingStaysWhereItIs() async throws {
        let part = (0 ..< 12).map { "line \($0)\n" }.joined()
        try await self.open((0 ..< 30).map { "* H\($0)\n\(part)" }.joined())
        self.base.window.layoutIfNeeded()
        try self.place("* H15^\n")
        self.textView.scrollRangeToVisible(self.textView.selectedRange())
        self.textView.displayIfNeeded()
        func top() -> CGFloat {
            return self.textView.firstRect(forCharacterRange: self.textView.selectedRange(), actualRange: nil).minY
        }
        let before = top()
        for shift in [false, false, true, true] {
            try self.tab(shift: shift)
            #expect(abs(top() - before) < 1)
        }
        self.close()
    }
}

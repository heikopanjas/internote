import AppKit
import Testing

@testable import Internote

/// What the user does in a text that hides its markup. The caret and the selection are written into the source as `|`.
@MainActor
struct MarkupTextViewTests {
    static let none = NSRange(location: NSNotFound, length: 0)

    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
    let textView = MarkupTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 300))
    let restyler: Restyler
    let guardian = TextKit1Guard()

    /// Styles the text after every change, as the capture panel does.
    @MainActor
    final class Restyler: NSObject, NSTextViewDelegate {
        let styler = NoteStyler(settings: .standard)

        func textDidChange(_ notification: Notification) {
            if let textView = notification.object as? NSTextView, textView.hasMarkedText() == false, let storage = textView.textStorage {
                self.styler.style(storage)
            }
        }
    }

    init() {
        self.restyler = Restyler()
        self.textView.isRichText = false
        self.textView.allowsUndo = true
        self.textView.delegate = self.restyler
        self.window.isReleasedWhenClosed = false
        self.window.contentView = self.textView
        self.window.makeFirstResponder(self.textView)
    }

    func show(_ marked: String) throws {
        let parts = marked.components(separatedBy: "|").map { ($0 as NSString).length }
        let storage = try #require(self.textView.textStorage)
        storage.setAttributedString(NSAttributedString(string: marked.replacing("|", with: "")))
        self.restyler.styler.style(storage)
        self.textView.setSelectedRange(NSRange(location: parts[0], length: parts.count > 2 ? parts[1] : 0))
    }

    var state: String {
        let range = self.textView.selectedRange()
        let text = NSMutableString(string: self.textView.string)
        if range.length > 0 {
            text.insert("|", at: range.upperBound)
        }
        text.insert("|", at: range.location)
        return text as String
    }

    func type(_ text: String) {
        for character in text {
            self.textView.insertText(String(character), replacementRange: Self.none)
        }
    }

    @Test(arguments: [
        ("|* Kopf\n", "moveRight:", "* K|opf\n"), ("Ein|\n* Kopf\n", "moveRight:", "Ein\n* |Kopf\n"), ("Ein\n* |Kopf\n", "moveLeft:", "Ein|\n* Kopf\n"),
        ("* |Kopf\n", "moveLeft:", "* |Kopf\n"), ("Ein |/kur/ x\n", "moveRight:", "Ein /k|ur/ x\n"), ("Ein /ku|r/ x\n", "moveForward:", "Ein /kur/| x\n"),
        ("Ein /kur/| x\n", "moveBackward:", "Ein /ku|r/ x\n"), ("|[[https://a.de][Link]]\n", "moveRight:", "[[https://a.de][L|ink]]\n"),
        ("|- [ ] Milch\n", "moveRight:", "- [ ]| Milch\n"), ("- [ ]| Milch\n", "moveLeft:", "|- [ ] Milch\n"), ("a|b\n", "moveRight:", "ab|\n"),
        ("Ein |/kur/\n", "moveRightAndModifySelection:", "Ein |/k|ur/\n"), ("Ein /kur/| x\n", "moveLeftAndModifySelection:", "Ein /ku|r/| x\n"),
        ("a|bc\n", "moveForwardAndModifySelection:", "a|b|c\n"), ("|a\n", "moveBackwardAndModifySelection:", "|a\n"), ("a|b|c\n", "moveRight:", "ab|c\n")
    ])
    func arrowKeysMoveByWhatShows(before: String, command: String, after: String) throws {
        try self.show(before)
        self.textView.doCommand(by: Selector(command))
        #expect(self.state == after)
    }

    @Test(arguments: [
        ("Ein /kursiv/| x\n", "deleteBackward:", "Ein /kursi/| x\n"), ("Ein /k/| x\n", "deleteBackward:", "Ein | x\n"), ("[[id:a][L]]|\n", "deleteBackward:", "|\n"),
        ("* |Kopf\n", "deleteBackward:", "|Kopf\n"), ("* T|\n", "deleteBackward:", "* |\n"), ("- [ ] |Milch\n", "deleteBackward:", "|Milch\n"),
        ("- |Milch\n", "deleteBackward:", "|Milch\n"), ("- [ ]| Milch\n", "deleteBackward:", "| Milch\n"), ("Ei|\n- [ ] Milch\n", "deleteForward:", "Ei|Milch\n"),
        ("ab|\n", "deleteBackward:", "a|\n"),
        ("|a\n", "deleteBackward:", "|a\n"), ("|a\n", "deleteWordBackward:", "|a\n"), ("|/k/ x\n", "deleteForward:", "| x\n"), ("Ein|\n* Kopf\n", "deleteForward:", "Ein|Kopf\n"),
        ("|/k/", "deleteBackward:", "|/k/"),
        ("a|b\n", "deleteForward:", "a|\n"), ("Ein /|kur|/ x\n", "deleteBackward:", "Ein | x\n"), ("Ein /kur/| x\n", "deleteWordBackward:", "Ein | x\n"),
        ("* |Kopf\n", "deleteToBeginningOfLine:", "|Kopf\n"), ("ab cd|\n", "deleteWordBackward:", "ab |\n"), ("ab|\n", "deleteToBeginningOfLine:", "|\n"),
        ("Ein |/kur/\n", "deleteToEndOfParagraph:", "Ein |\n"), ("Ein |/|kur/\n", "deleteBackward:", "Ein |/|kur/\n")
    ])
    func deletingRemovesWhatShows(before: String, command: String, after: String) throws {
        try self.show(before)
        let source = self.textView.string
        self.textView.doCommand(by: Selector(command))
        #expect(self.state == after)
        while self.textView.undoManager?.canUndo == true {
            self.textView.undoManager?.undo()
        }
        #expect(self.textView.string == source)
    }

    @Test(arguments: [
        ("|\n", "* Kopf", "* Kopf|\n"), ("|\n", "Ein /kursives/ Wort", "Ein /kursives/ Wort|\n"), ("Ein /kursiv/| x\n", "es", "Ein /kursives/| x\n"),
        ("Ein /kursiv/| x\n", " und", "Ein /kursiv/ und| x\n"), ("|\n", "src /usr/local/bin x", "src /usr/local/bin x|\n"), ("|\n", "- [ ] Milch", "- [ ] Milch|\n"),
        ("|- [ ] Milch\n", "  ", "  |- [ ] Milch\n"), ("|- [ ] Milch\n", "Ei", "- [ ] Ei|Milch\n"),
        ("|\n", "[[id:a][Link]]s", "[[id:a][Link]]s|\n"), ("* |Kopf\n", "Ein ", "* Ein |Kopf\n"), ("Ein /|kursiv|/ x\n", "ab", "Ein /ab/| x\n"),
        ("|Ein /kur|siv/ x\n", "a", "a|/siv/ x\n")
    ])
    func typingGoesWhereItBelongs(before: String, typed: String, after: String) throws {
        try self.show(before)
        self.type(typed)
        #expect(self.state == after)
    }

    @Test func returnAtAHeadingsStartMovesItDown() throws {
        try self.show("* |Kopf\n")
        self.textView.insertText("\n", replacementRange: Self.none)
        #expect(self.state == "\n* |Kopf\n")
    }

    @Test func movingTheCaretEndsWhatWasTyped() throws {
        try self.show("|\n")
        self.type("/kursiv/")
        self.textView.setSelectedRange(NSRange(location: 8, length: 0))
        self.type("e")
        #expect(self.state == "/kursive/|\n")
    }

    @Test(arguments: [("Ein /kursiv/| x\n", "Ein /kursivé/| x\n"), ("|Ein /kur|siv/\n", "é|/siv/\n"), ("a|b|c\n", "aé|c\n"), ("a|b\n", "aé|b\n"), ("|- [ ] Milch\n", "- [ ] é|Milch\n")])
    func compositionsGoWhereTheirLetterDoes(before: String, after: String) throws {
        try self.show(before)
        self.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: Self.none)
        #expect(self.textView.hasMarkedText() == true)
        // The composition can be seen beside hidden markup.
        let composed = self.textView.markedRange().location
        let font = try #require(self.textView.textStorage?.attribute(.font, at: composed, effectiveRange: nil) as? NSFont)
        #expect(font.pointSize > 10)
        #expect(self.textView.textStorage?.attribute(.foregroundColor, at: composed, effectiveRange: nil) as? NSColor != .clear)
        self.textView.insertText("é", replacementRange: Self.none)
        #expect(self.state == after)
    }

    @Test func cutCopyAndPasteKeepMarkupWhole() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.panjas.internote.tests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        try self.show("Ein /|kursiv|/ x\n")
        // The types AppKit copies with.
        #expect(self.textView.writeSelection(to: pasteboard, types: self.textView.writablePasteboardTypes) == true)
        #expect(pasteboard.string(forType: .string) == "/kursiv/")
        _ = self.textView.writeSelection(to: pasteboard, type: .rtf)
        self.textView.delete(nil)
        #expect(self.state == "Ein | x\n")
        try self.show("a|b|c\n")
        self.textView.delete(nil)
        #expect(self.state == "a|c\n")
        pasteboard.clearContents()
        pasteboard.setString("neu", forType: .string)
        for (before, after) in [("Ein /kur|siv/ Wort|\n", "Ein /kur/neu|\n"), ("Ein /kursiv/| x\n", "Ein /kursiv/neu| x\n"), ("a|b|c\n", "aneu|c\n")] {
            try self.show(before)
            #expect(self.textView.readSelection(from: pasteboard, type: .string) == true)
            #expect(self.state == after)
        }
    }

    @Test func theColumnStaysInTheMiddleAndKeepsItsWidth() {
        var insets: [CGFloat] = []
        let view = MarkupTextView(frame: NSRect(x: 0, y: 0, width: 900, height: 300))
        view.onInsetChange = { insets.append($0) }
        view.margins = NSSize(width: 24, height: 20)
        #expect(insets.last == 29)
        view.columnWidth = 500
        // The text starts after the column's side and the container's padding.
        #expect(insets.last == 200)
        #expect(view.textContainerInset == NSSize(width: 195, height: 20))
        for width in [901.0, 903.5, 1_200, 700] {
            view.setFrameSize(NSSize(width: width, height: 300))
            #expect(view.textContainer?.size.width == 510)
        }
        // A narrow view has the least margins, and so has the full width.
        view.setFrameSize(NSSize(width: 400, height: 300))
        #expect(insets.last == 29)
        view.setFrameSize(NSSize(width: 900, height: 300))
        view.columnWidth = nil
        #expect(insets.last == 29)
    }

    @Test func linesBecomeListsInOneStep() throws {
        try self.show("Ein Wort|\n")
        let item = NSMenuItem(title: "", action: #selector(MarkupTextView.toggleList(_:)), keyEquivalent: "l")
        item.representedObject = ListItemEdit.Kind.checkbox
        #expect(self.textView.validateUserInterfaceItem(item) == true)
        #expect(item.state == .off)
        self.textView.toggleList(item)
        #expect(self.textView.string == "- [ ] Ein Wort\n")
        #expect(self.textView.selectedRange() == NSRange(location: 14, length: 0))
        #expect(self.textView.validateUserInterfaceItem(item) == true)
        #expect(item.state == .on)
        self.textView.toggleList(item)
        #expect(self.textView.string == "Ein Wort\n")
        // Without a kind nothing happens, and a heading stays one.
        self.textView.toggleList(nil)
        try self.show("* Ko|pf\n")
        self.textView.toggleList(item)
        #expect(self.textView.string == "* Kopf\n")
        // A title has no lists.
        try self.show("Ein Wort|\n")
        self.textView.takesFormats = false
        #expect(self.textView.validateUserInterfaceItem(item) == false)
        #expect(item.state == .off)
        self.textView.toggleList(item)
        #expect(self.textView.string == "Ein Wort\n")
    }

    /// A link goes only where it was asked for. An ID for a heading may come before it meanwhile, and nothing else.
    @Test(arguments: [
        ("* H\n:PROPERTIES:\n:ID: n\n:END:\nEin Wort\n", 4, true), ("* H\n:ID: n\nEin Wort\n", 4, true), ("* H\nEin Wort\n", 0, true), ("* H\nneu\nEin Wort\n", 4, false),
        ("* H\nEin Wert\n", 0, false)
    ])
    func aPendingLinkNeedsItsText(text: String, line: Int, isWritten: Bool) throws {
        try self.show("* H\nEin |Wort|\n")
        let link = try #require(self.textView.pendingLink(title: nil))
        self.textView.string = text
        let end = (text as NSString).length
        self.textView.setSelectedRange(NSRange(location: end - 5, length: 4))
        #expect(self.textView.insert(link, to: "id:n") == isWritten)
        #expect(self.textView.string.contains("[[id:n][Wort]]") == isWritten)
    }

    @Test func aPendingLinkNeedsItsSelection() throws {
        try self.show("Ein |Wort|\n")
        let link = try #require(self.textView.pendingLink(title: nil))
        self.textView.setSelectedRange(NSRange(location: 0, length: 0))
        #expect(self.textView.insert(link, to: "id:n") == false)
        self.textView.isEditable = false
        #expect(self.textView.pendingLink(title: nil) == nil)
    }

    @Test func aLinkIsAskedForAndWritten() throws {
        try self.show("Ein |Wort| hier\n")
        let item = NSMenuItem(title: "", action: #selector(MarkupTextView.insertLink(_:)), keyEquivalent: "l")
        #expect(self.textView.validateUserInterfaceItem(item) == true)
        self.textView.insertLink(nil)
        var asked = 0
        self.textView.onInsertLink = { asked += 1 }
        self.textView.insertLink(nil)
        #expect(asked == 1)
        let link = try #require(self.textView.pendingLink(title: "T"))
        #expect(self.textView.insert(link, to: "a[1]") == false)
        #expect(self.textView.insert(link, to: "id:x") == true)
        #expect(self.textView.string == "Ein [[id:x][Wort]] hier\n")
        // It belongs to the text there was.
        #expect(self.textView.insert(link, to: "id:y") == false)
        #expect(self.textView.string == "Ein [[id:x][Wort]] hier\n")
        // Where none can go nothing is asked.
        try self.show("# Ein| Wort\n")
        self.textView.insertLink(nil)
        #expect(asked == 1)
        try self.show("Ein| Wort\n")
        self.textView.takesFormats = false
        self.textView.insertLink(nil)
        #expect(asked == 1)
        #expect(self.textView.validateUserInterfaceItem(item) == false)
    }

    /// The menu item of a format.
    func item(_ format: TextFormat) -> NSMenuItem {
        let item = NSMenuItem(title: format.displayName, action: #selector(MarkupTextView.toggleFormat(_:)), keyEquivalent: "")
        item.representedObject = format
        return item
    }

    @Test func aFormatGoesOnAndOffAndIsCheckedInTheMenu() throws {
        try self.show("Ein |Wort| hier\n")
        let bold = self.item(.bold)
        #expect(self.textView.validateUserInterfaceItem(bold) == true)
        #expect(bold.state == .off)
        self.textView.toggleFormat(bold)
        #expect(self.state == "Ein *|Wort|* hier\n")
        #expect(self.textView.validateUserInterfaceItem(bold) == true)
        #expect(bold.state == .on)
        self.textView.toggleFormat(self.item(.italic))
        #expect(self.textView.string == "Ein /*Wort*/ hier\n")
        self.textView.toggleFormat(bold)
        #expect(self.textView.string == "Ein /Wort/ hier\n")
        self.textView.undoManager?.undo()
        #expect(self.textView.string == "Ein Wort hier\n")
        // Without a format nothing happens, and neither where org takes none.
        self.textView.toggleFormat(nil)
        try self.show("|a*b|\n")
        self.textView.toggleFormat(bold)
        #expect(self.state == "|a*b|\n")
        self.textView.isEditable = false
        #expect(self.textView.validateUserInterfaceItem(bold) == false)
        self.textView.isEditable = true
        self.textView.takesFormats = false
        #expect(self.textView.validateUserInterfaceItem(bold) == false)
        #expect(self.textView.validateUserInterfaceItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")) == true)
    }

    @Test func aFormatTurnedOnBetweenWordsAppliesToWhatIsTyped() throws {
        try self.show("Ein | hier\n")
        let bold = self.item(.bold)
        self.textView.toggleFormat(bold)
        #expect(self.textView.string == "Ein  hier\n")
        _ = self.textView.validateUserInterfaceItem(bold)
        #expect(bold.state == .on)
        self.type("zwei Worte")
        #expect(self.textView.string == "Ein *zwei Worte* hier\n")
        self.textView.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
        #expect(self.textView.string == "Ein *zwei Wort* hier\n")
        // Off again, and the next word is ordinary.
        self.type(" ")
        self.textView.toggleFormat(bold)
        self.type("und")
        #expect(self.textView.string == "Ein *zwei Wort* und hier\n")
        while self.textView.undoManager?.canUndo == true {
            self.textView.undoManager?.undo()
        }
        #expect(self.textView.string == "Ein  hier\n")
    }

    @Test func aSecondFormatJoinsAndMovingTheCaretEndsBoth() throws {
        try self.show("|\n")
        self.textView.toggleFormat(self.item(.bold))
        self.textView.toggleFormat(self.item(.italic))
        self.type("ab")
        #expect(self.textView.string == "*/ab/*\n")
        self.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: Self.none)
        self.textView.insertText("é", replacementRange: Self.none)
        #expect(self.textView.string == "*/abé/*\n")
        // Also as the first letter of the next word.
        self.type(" ")
        self.textView.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: Self.none)
        self.textView.insertText("é", replacementRange: Self.none)
        #expect(self.textView.string == "*/abé é/*\n")
        self.type(" ")
        self.textView.setSelectedRange(NSRange(location: (self.textView.string as NSString).length, length: 0))
        self.type("c")
        #expect(self.textView.string == "*/abé é/* \nc")
        // A new line ends a format, and Backspace with nothing typed is an ordinary one.
        try self.show("a |\n")
        self.textView.toggleFormat(self.item(.code))
        self.type("x\ny")
        #expect(self.textView.string == "a ~x~\ny\n")
        try self.show("a |\n")
        self.textView.toggleFormat(self.item(.code))
        self.textView.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
        #expect(self.textView.string == "a\n")
        // Org takes no marker after this one.
        try self.show("a;|\n")
        self.textView.toggleFormat(self.item(.code))
        self.type("x")
        #expect(self.textView.string == "a;x\n")
    }

    @Test func markersAreDrawnAndTheTextStaysTheSource() throws {
        let source = "Text\n- [X] Brot\n"
        try self.show(source)
        let storage = try #require(self.textView.textContentStorage)
        #expect(self.textView.textContentStorage(storage, textParagraphWith: NSRange(location: 0, length: 5)) == nil)
        let paragraph = try #require(self.textView.textContentStorage(storage, textParagraphWith: NSRange(location: 5, length: 11)))
        #expect(paragraph.attributedString.string == "- \u{FFFC}X]\u{FFFC}Brot\n")
        #expect(paragraph.attributedString.attribute(.link, at: 2, effectiveRange: nil) as? String == NoteStyler.checkboxLink)
        #expect(self.textView.string == source)
        #expect(self.guardian.fallbackCount == 0)
        #expect(MarkupTextView(coder: NSCoder()) == nil)
        // A text view without a text has nothing to draw.
        let bare = MarkupTextView(frame: .zero, textContainer: nil)
        bare.margins = NSSize(width: 10, height: 0)
        #expect(bare.textContainerInset.width == 10)
        #expect(bare.textContentStorage(storage, textParagraphWith: NSRange(location: 0, length: 0)) == nil)
    }
}

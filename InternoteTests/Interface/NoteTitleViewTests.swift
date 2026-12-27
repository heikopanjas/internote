import AppKit
import Testing

@testable import Internote

@MainActor
struct NoteTitleViewTests {
    let body = NoteTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    let header: NoteHeaderView
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)

    init() {
        self.header = NoteHeaderView(inset: 20, body: self.body)
        self.window.isReleasedWhenClosed = false
        let stack = NSStackView(views: [self.header, self.body])
        stack.orientation = .vertical
        self.window.contentView = stack
        self.window.setContentSize(NSSize(width: 400, height: 300))
        self.window.makeFirstResponder(self.title)
    }

    var title: NoteTextView {
        return self.header.titleView.textView
    }

    func insert(_ text: String) {
        self.title.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    @Test func theTitleGrowsWithItsLinesAndThePlaceholderShowsWithoutOne() throws {
        let view = self.header.titleView
        view.setFrameSize(NSSize(width: 300, height: 40))
        let line = view.intrinsicContentSize.height
        #expect(view.placeholder.isHidden == false)
        #expect(view.placeholder.stringValue == "Title")
        self.insert("Kurz")
        #expect(view.placeholder.isHidden == true)
        #expect(view.intrinsicContentSize.height == line)
        self.insert(String(repeating: " und noch etwas mehr", count: 5))
        #expect(view.intrinsicContentSize.height > 2 * line - 20)
        // The frame holds every line the text view lays out.
        let manager = try #require(self.title.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        #expect(self.title.frame.height >= manager.usageBoundsForTextContainer.height.rounded(.down))
        let height = view.intrinsicContentSize.height
        view.apply(TypographySettings(readingFont: .charter, textSize: .large, lineSpacing: .loose, characterSpacing: .tight))
        #expect(view.intrinsicContentSize.height > height)
        #expect(NoteTitleView(coder: NSCoder()) == nil)
        #expect(NoteHeaderView(coder: NSCoder()) == nil)
    }

    @Test(arguments: [#selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertLineBreak(_:)), #selector(NSResponder.moveDown(_:))])
    func commandsGoOnInTheText(command: Selector) {
        self.body.string = "Text"
        self.insert("Titel")
        self.title.doCommand(by: command)
        #expect(self.window.firstResponder === self.body)
        #expect(self.body.selectedRange() == NSRange(location: 0, length: 0))
        #expect(self.title.string == "Titel")
        #expect(self.body.string == "Text")
    }

    @Test func theTextLeadsBackToTheTitle() {
        self.body.string = "Text"
        self.insert("Titel")
        self.window.makeFirstResponder(self.body)
        self.body.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(self.header.titleView.handleInBody(#selector(NSResponder.moveUp(_:))) == false)
        self.body.setSelectedRange(NSRange(location: 0, length: 0))
        #expect(self.header.titleView.handleInBody(#selector(NSResponder.moveDown(_:))) == false)
        self.header.isHidden = true
        #expect(self.header.titleView.handleInBody(#selector(NSResponder.moveUp(_:))) == false)
        self.header.isHidden = false
        #expect(self.header.titleView.handleInBody(#selector(NSResponder.moveUp(_:))) == true)
        #expect(self.header.titleView.isFocused == true)
        #expect(self.title.selectedRange() == NSRange(location: 5, length: 0))
        // From a heading, too, whose hidden stars are before the caret.
        self.body.string = "* Kopf"
        self.body.textStorage?.addAttribute(NoteStyler.hiddenMarkerAttribute, value: HiddenMarkup(kind: .heading), range: NSRange(location: 0, length: 2))
        self.body.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(self.header.titleView.handleInBody(#selector(NSResponder.moveUp(_:))) == true)
        // Within the title the arrows work as usual, and Escape does nothing without an owner.
        self.title.setSelectedRange(NSRange(location: 1, length: 0))
        #expect(self.header.titleView.textView(self.title, doCommandBy: #selector(NSResponder.moveDown(_:))) == false)
        #expect(self.header.titleView.textView(self.title, doCommandBy: #selector(NSResponder.cancelOperation(_:))) == false)
        #expect(self.header.titleView.textView(self.title, doCommandBy: #selector(NSResponder.moveLeft(_:))) == false)
    }

    @Test func severalLinesAreSplitBetweenTitleAndText() {
        var changes: [String] = []
        self.header.titleView.onChange("ignored")
        self.header.titleView.onChange = { changes.append($0) }
        self.insert("\n \n")
        #expect(self.title.string == "")
        self.insert("\n Einkauf \r\n\n- [ ] Milch\n- [ ] Brot\n")
        #expect(self.title.string == "Einkauf")
        #expect(self.body.string == "- [ ] Milch\n- [ ] Brot")
        #expect(self.window.firstResponder === self.body)
        self.window.makeFirstResponder(self.title)
        self.title.setSelectedRange(NSRange(location: 7, length: 0))
        self.insert(" heute\nEier")
        #expect(self.title.string == "Einkauf heute")
        #expect(self.body.string == "Eier\n- [ ] Milch\n- [ ] Brot")
        self.insert(" bald\n")
        #expect(self.title.string == "Einkauf heute bald")
        #expect(changes == ["Einkauf", "Einkauf heute", "Einkauf heute bald"])
    }

    @Test func showingKeepsWhatIsBeingTyped() {
        var changes = 0
        self.header.titleView.onChange = { _ in changes += 1 }
        self.header.titleView.show("Alt")
        #expect(self.title.string == "Alt")
        #expect(changes == 0)
        self.insert(" ")
        self.header.titleView.show("Alt")
        #expect(self.title.string == "Alt ")
        #expect(changes == 1)
        self.title.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        self.header.titleView.show("Neu")
        #expect(self.title.string == "Alt ´")
        #expect(changes == 1)
        self.title.unmarkText()
    }

    @Test func theWholeTitleHasItsFont() throws {
        let fonts = { () -> [NSFont?] in
            var fonts: [NSFont?] = []
            let text = self.title.attributedString()
            text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, _, _ in fonts.append(value as? NSFont) }
            return fonts
        }
        let font = try #require(self.header.titleView.placeholder.font)
        #expect(font.pointSize > 20)
        self.header.titleView.show("Alt")
        #expect(fonts() == [font])
        self.insert(" und neu")
        #expect(fonts() == [font])
        self.header.titleView.show("")
        self.header.titleView.show("Anders")
        #expect(fonts() == [font])
        let undoManager = try #require(self.title.undoManager)
        undoManager.undo()
        #expect(fonts().allSatisfy { $0 == font })
        self.header.titleView.apply(TypographySettings(readingFont: .charter, textSize: .large, lineSpacing: .loose, characterSpacing: .tight))
        self.header.titleView.show("Groß")
        #expect(fonts() == [self.header.titleView.placeholder.font])
    }

    @Test func drawsAPanelWithALine() throws {
        self.header.setFrameSize(NSSize(width: 200, height: 60))
        let image = try #require(self.header.bitmapImageRepForCachingDisplay(in: self.header.bounds))
        self.header.cacheDisplay(in: self.header.bounds, to: image)
        #expect(image.colorAt(x: 4, y: image.pixelsHigh - 1) != image.colorAt(x: 4, y: 8))
    }
}

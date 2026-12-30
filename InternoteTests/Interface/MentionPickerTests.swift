import AppKit
import Testing

@testable import Internote

@MainActor
struct MentionPickerTests {
    /// Forwards the text view's changes, as the editor and the capture panel do.
    final class Forwarder: NSObject, NSTextViewDelegate {
        weak var picker: MentionPicker?

        func textDidChange(_ notification: Notification) {
            self.picker?.textDidChange()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            self.picker?.follow()
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            return self.picker?.handle(commandSelector) == true
        }
    }

    let window = NSWindow(contentRect: NSRect(x: 200, y: 300, width: 500, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
    let textView = NSTextView(usingTextLayoutManager: true)
    let picker: MentionPicker
    let forwarder = Forwarder()

    init() {
        self.window.isReleasedWhenClosed = false
        self.picker = MentionPicker(textView: self.textView)
        self.forwarder.picker = self.picker
        self.textView.delegate = self.forwarder
        self.textView.allowsUndo = true
        self.textView.frame = NSRect(x: 0, y: 0, width: 500, height: 200)
        self.textView.isVerticallyResizable = true
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 500, height: 200))
        scrollView.documentView = self.textView
        self.window.contentView = scrollView
        self.window.makeFirstResponder(self.textView)
        self.picker.suggestions = { MentionSuggestions(contexts: ["Büro", "Garden-Work", "Home", "Zwei Wörter"], tags: ["shopping"]) }
    }

    func type(_ text: String) async {
        for character in text {
            self.textView.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
            await self.picker.loadTask?.value
            await self.picker.takeTask?.value
        }
    }

    func press(_ command: Selector) {
        self.textView.doCommand(by: command)
    }

    @Test func typingTheSignOffersTheNames() async {
        await self.type("Milch @")
        #expect(self.picker.rows == [.existing("Büro"), .existing("Garden_Work"), .existing("Home")])
        // The list shows names with spaces.
        #expect((self.picker.tableView(self.picker.panel.tableView, viewFor: nil, row: 1) as? MentionCellView)?.textField?.stringValue == "Garden Work")
        #expect(self.picker.panel.isShown == true)
        #expect(self.picker.panel.parent === self.window)
        #expect(self.picker.panel.canBecomeKey == false)
        #expect(self.picker.panel.tableView.numberOfRows == 3)
        #expect(self.picker.panel.tableView.selectedRow == 0)
        self.picker.close()
        #expect(self.picker.panel.isShown == false)
        #expect(self.picker.panel.parent == nil)
        #expect(self.picker.mention == nil)
        self.picker.close()
    }

    @Test func aClosedListCanStillBeLaidOut() async {
        let tableView = self.picker.panel.tableView
        for _ in 0 ..< 2 {
            await self.type(" @")
            #expect(tableView.numberOfRows == 3)
            self.picker.close()
            tableView.needsLayout = true
            self.picker.panel.contentView?.layoutSubtreeIfNeeded()
            #expect(tableView.numberOfRows == 0)
        }
    }

    @Test func typingNarrowsTheListIgnoringCaseAndAccents() async {
        await self.type("@BU")
        #expect(self.picker.rows == [.existing("Büro"), .create("BU")])
        await self.type("R")
        self.press(#selector(NSResponder.deleteBackward(_:)))
        #expect(self.picker.rows == [.existing("Büro"), .create("BU")])
        self.picker.close()
        #expect(MentionPicker.rows(for: "o", in: ["Büro", "Ost", "x"]) == [.existing("Ost"), .existing("Büro"), .create("o")])
        #expect(MentionPicker.rows(for: "garden-work", in: ["Garden_Work"]) == [.existing("Garden_Work")])
        #expect(MentionPicker.rows(for: "12", in: ["a"]).isEmpty == true)
    }

    @Test func returnTakesTheNameOutOfTheTextAsOneEdit() async throws {
        // AppKit makes one undo group per event; without events, the test makes them.
        var taken: [Mention] = []
        self.picker.onTake = { taken.append($0) }
        let undoManager = try #require(self.textView.undoManager)
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        await self.type("Zu @g")
        undoManager.endUndoGrouping()
        undoManager.beginUndoGrouping()
        self.press(#selector(NSResponder.insertNewline(_:)))
        undoManager.endUndoGrouping()
        #expect(self.textView.string == "Zu ")
        #expect(self.textView.selectedRange() == NSRange(location: 3, length: 0))
        #expect(taken == [Mention(kind: .context, name: "Garden_Work")])
        #expect(self.picker.mention == nil)
        undoManager.undo()
        #expect(self.textView.string == "Zu @g")
        #expect(self.picker.mention == nil)
    }

    @Test func arrowsMoveAndStopAtTheEnds() async {
        await self.type("@")
        self.press(#selector(NSResponder.moveUp(_:)))
        #expect(self.picker.panel.tableView.selectedRow == 0)
        for _ in 0 ..< 5 {
            self.press(#selector(NSResponder.moveDown(_:)))
        }
        #expect(self.picker.panel.tableView.selectedRow == 2)
        self.press(#selector(NSResponder.insertTab(_:)))
        #expect(self.textView.string == "")
    }

    @Test func aNewNameIsCreatedAsTyped() async {
        var taken: [Mention] = []
        self.picker.onTake = { taken.append($0) }
        await self.type("#Ganz-Neu")
        #expect(self.picker.rows == [.create("Ganz_Neu")])
        self.picker.clicked(nil)
        #expect(self.textView.string == "")
        self.picker.clicked(nil)
        #expect(taken == [Mention(kind: .tag, name: "Ganz_Neu")])
    }

    @Test func theSpaceAfterTheNameGoesWithIt() async {
        self.textView.string = "a  b"
        self.textView.setSelectedRange(NSRange(location: 2, length: 0))
        await self.type("#s")
        self.press(#selector(NSResponder.insertNewline(_:)))
        #expect(self.textView.string == "a b")
    }

    @Test func withoutNamesAHintSaysWhatToDo() async throws {
        self.picker.suggestions = { MentionSuggestions() }
        for (sign, words) in [("@", "context"), ("#", "tag")] {
            self.textView.string = ""
            await self.type(sign)
            #expect(self.picker.rows == [.hint])
            #expect(self.picker.panel.tableView.selectedRow == -1)
            #expect(self.picker.tableView(self.picker.panel.tableView, shouldSelectRow: 0) == false)
            let cell = try #require(self.picker.tableView(self.picker.panel.tableView, viewFor: nil, row: 0) as? MentionCellView)
            #expect(cell.textField?.stringValue.contains(words) == true)
            self.press(#selector(NSResponder.insertNewline(_:)))
            #expect(self.textView.string == sign + "\n")
            #expect(self.picker.mention == nil)
        }
    }

    @Test func defaultsOfferNothing() async {
        let picker = MentionPicker(textView: self.textView)
        #expect(await picker.suggestions() == MentionSuggestions())
        #expect(picker.isEnabled() == true)
    }

    @Test func signsInCodeOpenNothing() async {
        await self.type("=a #b")
        #expect(self.picker.mention == nil)
        #expect(self.textView.string == "=a #b")
    }

    @Test func escapeSpaceAndLeavingCloseTheList() async {
        await self.type("@h")
        self.press(#selector(NSResponder.cancelOperation(_:)))
        #expect(self.picker.mention == nil)
        await self.type("o")
        #expect(self.picker.mention == nil)
        #expect(self.picker.handle(#selector(NSResponder.moveDown(_:))) == false)
        await self.type(" @h")
        #expect(self.picker.handle(#selector(NSResponder.moveLeft(_:))) == false)
        await self.type(" ")
        #expect(self.picker.mention == nil)
        await self.type("#s")
        self.textView.setSelectedRange(NSRange(location: 0, length: 0))
        #expect(self.picker.mention == nil)
        await self.picker.takeTask?.value
        // Escape kept the first; the others left the text.
        #expect(self.textView.string == "@ho")
        self.textView.setSelectedRange(NSRange(location: 3, length: 0))
        await self.type(" @")
        self.textView.setSelectedRange(NSRange(location: 0, length: 3))
        #expect(self.picker.mention == nil)
    }

    @Test func movingIntoAMentionOrTurningItOffShowsNothing() async {
        self.textView.string = "@Home"
        self.textView.setSelectedRange(NSRange(location: 5, length: 0))
        self.picker.textDidChange()
        #expect(self.picker.mention == nil)
        self.picker.isEnabled = { false }
        self.textView.string = ""
        await self.type("@")
        #expect(self.picker.mention == nil)
    }

    @Test func aListWithoutRowsHidesUntilThereAreSome() async {
        await self.type("#12")
        #expect(self.picker.rows.isEmpty == true)
        #expect(self.picker.panel.isShown == false)
        await self.type("a")
        #expect(self.picker.rows == [.create("12a")])
        #expect(self.picker.panel.isShown == true)
        self.picker.close()
    }

    @Test func compositionsAreWaitedFor() async {
        await self.type("@B")
        self.textView.setMarkedText("¨", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.picker.mention?.name == "B")
        await self.type("ü")
        #expect(self.picker.mention?.name == "Bü")
        self.picker.close()
    }

    @Test func namesThatArriveTooLateAreDropped() async {
        var release: CheckedContinuation<Void, Never>?
        self.picker.suggestions = {
            await withCheckedContinuation { release = $0 }
            return MentionSuggestions(contexts: ["Spät"])
        }
        self.textView.insertText("@", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(await waitUntil { release != nil } == true)
        self.textView.insertText("s", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(self.picker.panel.isShown == false)
        self.picker.close()
        release?.resume()
        await self.picker.loadTask?.value
        #expect(self.picker.rows.isEmpty == true)
    }

    /// Lets a test answer each request for names when it wants to.
    func holdSuggestions() -> () -> [CheckedContinuation<MentionSuggestions, Never>] {
        var waiting: [CheckedContinuation<MentionSuggestions, Never>] = []
        self.picker.suggestions = {
            return await withCheckedContinuation { waiting.append($0) }
        }
        return { waiting }
    }

    @Test func namesOfAnEarlierListNeverShowInALaterOne() async throws {
        let waiting = self.holdSuggestions()
        let names = MentionSuggestions(contexts: ["Home"], tags: ["shopping"])
        let start = NSRange(location: NSNotFound, length: 0)
        self.textView.insertText("@", replacementRange: start)
        let first = try #require(self.picker.loadTask)
        #expect(await waitUntil { waiting().count == 1 })
        // A tag at the same place, while the contexts are still being read.
        self.textView.string = ""
        self.picker.close()
        self.textView.insertText("#", replacementRange: start)
        let second = try #require(self.picker.loadTask)
        #expect(await waitUntil { waiting().count == 2 })
        waiting()[1].resume(returning: names)
        await second.value
        #expect(self.picker.rows == [.existing("shopping")])
        waiting()[0].resume(returning: names)
        await first.value
        #expect(self.picker.rows == [.existing("shopping")])
        self.picker.close()
    }

    @Test func escapeWorksWhileTheNamesAreRead() async throws {
        let waiting = self.holdSuggestions()
        self.textView.insertText("@", replacementRange: NSRange(location: NSNotFound, length: 0))
        let load = try #require(self.picker.loadTask)
        #expect(await waitUntil { waiting().count == 1 })
        #expect(self.picker.handle(#selector(NSResponder.insertNewline(_:))) == false)
        #expect(self.picker.handle(#selector(NSResponder.cancelOperation(_:))) == true)
        #expect(self.picker.mention == nil)
        #expect(self.picker.handle(#selector(NSResponder.cancelOperation(_:))) == false)
        waiting()[0].resume(returning: MentionSuggestions(contexts: ["Home"]))
        await load.value
        #expect(self.picker.panel.isShown == false)
        // What was typed stays ordinary text.
        await self.type("Home ")
        #expect(self.textView.string == "@Home ")
    }

    /// The shortest of three runs, so a busy machine matters less.
    static func time(_ work: () -> Void) -> Duration {
        return (0 ..< 3).map { _ in ContinuousClock().measure(work) }.min() ?? .zero
    }

    @Test func rowsKeepTheirOrderAndGrowWithTheNumberOfNames() {
        let names = ["Alt", "Büro", "Neubau", "Bau", "bauen"]
        #expect(MentionPicker.rows(for: "bau", in: names) == [.existing("Bau"), .existing("bauen"), .existing("Neubau")])
        #expect(MentionPicker.rows(for: "", in: names) == names.map { .existing($0) })
        let few = (0 ..< 1_000).map { "Name\($0)" }
        let many = (0 ..< 8_000).map { "Name\($0)" }
        let time = { (names: [String]) in
            return Self.time { _ = MentionPicker.rows(for: "7", in: names) }
        }
        #expect(time(many) < time(few) * 24)
    }

    /// Queries and AI messages only offer names that notes have, in the same order.
    @Test(arguments: [MentionPicker.Use.completing, .attaching])
    func onlyNamesThatNotesHaveAreOfferedElsewhere(use: MentionPicker.Use) {
        let names = ["Alt", "Büro", "Neubau", "Bau", "bauen"]
        let rows = { (typed: String) in MentionPicker.rows(for: typed, in: names, use: use) }
        #expect(rows("") == names.map { .existing($0) })
        #expect(rows("bau") == [.existing("Bau"), .existing("bauen"), .existing("Neubau")])
        #expect(rows("neu") == [.existing("Neubau")])
        #expect(rows("unbekannt").isEmpty == true)
        #expect(MentionPicker.rows(for: "", in: [], use: use).isEmpty == true)
        // In a note a new name can be made, and without names a hint says so.
        #expect(MentionPicker.rows(for: "neu", in: names) == [.existing("Neubau"), .create("neu")])
        #expect(MentionPicker.rows(for: "", in: []) == [.hint])
        let few = (0 ..< 1_000).map { "Name\($0)" }
        let many = (0 ..< 8_000).map { "Name\($0)" }
        for typed in ["", "7", "unbekannt"] {
            let time = { (names: [String]) in
                return Self.time { _ = MentionPicker.rows(for: typed, in: names, use: use) }
            }
            #expect(time(many) < time(few) * 24)
        }
    }

    @Test func losingTheWindowOrScrollingAwayClosesTheList() async throws {
        await self.type("@")
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: self.window)
        #expect(self.picker.mention == nil)
        self.textView.string = "\n" + String(repeating: "Zeile\n", count: 200)
        self.textView.setSelectedRange(NSRange(location: 0, length: 0))
        await self.type("@")
        #expect(self.picker.panel.isShown == true)
        let clipView = try #require(self.textView.enclosingScrollView?.contentView)
        clipView.scroll(to: NSPoint(x: 0, y: 2))
        #expect(self.picker.mention != nil)
        self.textView.setFrameSize(NSSize(width: 500, height: 4_000))
        clipView.scroll(to: NSPoint(x: 0, y: 2_000))
        #expect(self.picker.mention == nil)
    }

    @Test func theListGoesUnderTheLineOrAboveItAndStaysOnTheScreen() {
        let screen = NSRect(x: 0, y: 0, width: 1_000, height: 800)
        let below = MentionPickerPanel.frame(rows: 3, under: NSRect(x: 100, y: 500, width: 10, height: 20), in: screen)
        #expect(below == NSRect(x: 95, y: 414, width: 260, height: 82))
        let above = MentionPickerPanel.frame(rows: 20, under: NSRect(x: 990, y: 50, width: 10, height: 20), in: screen)
        #expect(above == NSRect(x: 740, y: 74, width: 260, height: 202))
        #expect(MentionPickerPanel.frame(rows: 3, under: NSRect(x: 100, y: 500, width: 10, height: 20), in: nil) == below)
    }

    @Test func theListHasRoundCorners() throws {
        let background = try #require(self.picker.panel.contentView as? NSVisualEffectView)
        let data = try #require(background.maskImage?.tiffRepresentation)
        let image = try #require(NSBitmapImageRep(data: data))
        #expect((image.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) < 0.5)
        #expect(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)?.alphaComponent == 1)
    }

    @Test func rowsLookSelectedWithoutTheFocus() throws {
        let row = MentionRowView(frame: NSRect(x: 0, y: 0, width: 100, height: 24))
        row.isEmphasized = false
        #expect(row.isEmphasized == true)
        row.isSelected = true
        let image = try #require(row.bitmapImageRepForCachingDisplay(in: row.bounds))
        row.cacheDisplay(in: row.bounds, to: image)
        #expect((image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)?.alphaComponent ?? 0) > 0.5)
        let cell = MentionCellView(text: "Home", symbol: "at")
        cell.backgroundStyle = .emphasized
        #expect(cell.imageView?.contentTintColor == .alternateSelectedControlTextColor)
        cell.backgroundStyle = .normal
        #expect(cell.imageView?.contentTintColor == .secondaryLabelColor)
        #expect(MentionCellView(coder: NSCoder()) == nil)
        #expect(MentionTableView().acceptsFirstMouse(for: nil) == true)
    }

    @Test func aPickerWithoutItsTextViewDoesNothing() {
        let picker = MentionPicker(textView: NSTextView(usingTextLayoutManager: true))
        picker.textDidChange()
        #expect(picker.mention == nil)
    }
}

import AppKit

/// A text view for styled org source that hides its markup (`NoteStyler`): the text is the source, and the user moves, types, and
/// deletes as if only what shows were there. The editor, the capture panel, and the Typography preview use it.
///
/// Only what the user does is adjusted. Changes the app makes through the text storage, undo, and redo change the source exactly as
/// they say. A text without hidden markup, such as a note's source, behaves as in any text view.
@MainActor
internal class MarkupTextView: NSTextView, @preconcurrency NSTextContentStorageDelegate, @preconcurrency NSTextLayoutManagerDelegate {
    /// Plain text, under its name and the older one AppKit copies it with.
    private static let textTypes: [NSPasteboard.PasteboardType] = [.string, NSPasteboard.PasteboardType("NSStringPboardType")]

    /// The paper the text is on, also around it.
    internal var tone = PaperTone.white {
        didSet {
            self.backgroundColor = self.tone.page
            self.enclosingScrollView?.backgroundColor = self.tone.page
        }
    }
    /// The least space around the text.
    internal var margins = NSSize.zero {
        didSet {
            self.centerColumn(in: self.frame.width)
        }
    }
    /// The width of the column of text, which stays in the middle of a wider view; nil for the full width.
    internal var columnWidth: CGFloat? {
        didSet {
            self.centerColumn(in: self.frame.width)
        }
    }
    /// Called with the space before the text whenever it changes, for what lines up with the text.
    internal var onInsetChange: (CGFloat) -> Void = { _ in }

    /// The change a command asks for, while it is only measured.
    private var measured: (range: NSRange, replacement: String)?
    private var isMeasuring = false
    /// Where the caret is right after the user typed a character that then became hidden markup, such as the second `/` of `/usr/`. What
    /// is typed next stays there, since it may show that the characters were no markup, as in `/usr/local`.
    private var typedMarkupEnd: Int?

    /// The lines of the table the user is typing, which show as text until the caret leaves them.
    internal var typedLines: NSRange?
    internal private(set) var isPasting = false
    /// Whether the text is changing, during which AppKit moves the caret on its own.
    private var isChangingText = false

    /// A format turned on without a selection, and what was typed in it. It ends when the caret goes elsewhere.
    private var formattedTyping: FormattedTyping?
    private var isTypingFormatted = false
    /// Whether the text takes formats and has headings and lists, unlike a note's title.
    internal var takesFormats = true

    /// The folded headings. `show(_:keeping:)` and `foldsFollow(_:changeInLength:)` change them.
    internal private(set) var folds = Folds()
    /// Called for ⌘L, to choose what to link to.
    internal var onInsertLink: () -> Void = {}
    /// Whether the drawers below headings are left out of view, as in a note, or show, as in its source. Set it before the text.
    internal var hidesDrawers = false
    /// The drawers that are left out of view.
    internal private(set) var drawers = HeadingDrawers()
    /// The headings of a pasted text whose ID one in the notes folder has already lose it.
    internal var isKnownID: (String) -> Bool = { _ in false }
    /// Lines that were folded, opened, hidden, or shown with a change of the text, which the view still shows as they were.
    private var staleLines: [NSRange] = []

    override internal init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.textContentStorage?.delegate = self
        self.textLayoutManager?.delegate = self
        // Fonts come from the settings, whose Fonts window must not follow the selection here.
        self.usesFontPanel = false
        // Links and checkboxes bring their own look from the styler; the text view only adds the pointing hand.
        self.linkTextAttributes = [.cursor: NSCursor.pointingHand]
    }

    override internal init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var hiddenText: HiddenText {
        return HiddenText(text: self.textStorage ?? NSTextStorage())
    }

    /// The scroll view shows beyond a short text.
    override internal func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        self.enclosingScrollView?.backgroundColor = self.tone.page
    }

    // MARK: - The column

    override internal func setFrameSize(_ newSize: NSSize) {
        guard newSize.width != self.frame.width else {
            super.setFrameSize(newSize)
            return
        }
        // Another width throws the layout away too, also when the column stays as wide as it is.
        self.keepingScrollPosition {
            // Before the text is laid out in the new size, so it is laid out once.
            self.centerColumn(in: newSize.width)
            super.setFrameSize(newSize)
            self.redrawTables()
        }
    }

    /// Gives both sides the space the column leaves. It isn't rounded, or the column would change its width, and the lines their breaks,
    /// by a point back and forth while the window is resized.
    private func centerColumn(in width: CGFloat) -> Void {
        let padding = self.textContainer?.lineFragmentPadding ?? 0
        let side = self.columnWidth.map { max(self.margins.width, (width - $0) / 2 - padding) } ?? self.margins.width
        let inset = NSSize(width: side, height: self.margins.height)
        if inset != self.textContainerInset {
            self.textContainerInset = inset
            self.redrawTables()
            self.onInsetChange(side + padding)
        }
    }

    // MARK: - List markers

    /// Shows the drawn bullets, checkboxes, and tables in place of their characters; the text storage keeps the source.
    internal func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange) -> NSTextParagraph? {
        let text = self.hiddenText.text
        let table = self.isTyped(range) == true ? nil : DrawnTable.shown(in: text, range: range, width: self.tableWidth)
        return (table ?? ListMarker.shown(in: text, range: range)).map(NSTextParagraph.init(attributedString:))
    }

    // MARK: - The caret

    /// Every caret goes through here, also a click's. In hidden markup it moves to the place where it shows.
    override internal func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        self.typedMarkupEnd = nil
        if self.isTypingFormatted == false {
            self.formattedTyping = nil
        }
        let shown = self.outsideFolds(ranges)
        let ranges = self.isChangingText == true ? shown : self.outsideTables(shown)
        defer {
            if self.isChangingText == false {
                self.leaveTypedLines()
            }
        }
        guard ranges.count == 1, let range = ranges.first?.rangeValue, range.length == 0, self.hasMarkedText() == false else {
            super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
            return
        }
        let caret = NSRange(location: self.hiddenText.caret(at: range.location), length: 0)
        super.setSelectedRanges([NSValue(range: caret)], affinity: affinity, stillSelecting: stillSelecting)
    }

    /// The text around the caret may have become markup, or stopped being it.
    override internal func didChangeText() {
        self.redrawStaleLines()
        super.didChangeText()
        self.isChangingText = false
        self.followTyping()
        let selection = self.selectedRange()
        guard selection.length == 0, self.hasMarkedText() == false else {
            return
        }
        if self.hiddenText.caret(at: selection.location) != selection.location || self.drawnTable(at: selection.location) != nil {
            self.setSelectedRange(selection)
        }
    }

    // MARK: - Commands

    override internal func doCommand(by selector: Selector) {
        if let table = self.selectedTable, self.handle(selector, with: table) == true {
            return
        }
        switch selector {
            case #selector(self.moveLeft(_:)), #selector(self.moveBackward(_:)):
                self.move(by: selector) { $0.character(before: $1).location }
            case #selector(self.moveRight(_:)), #selector(self.moveForward(_:)):
                self.move(by: selector) { $0.character(after: $1).upperBound }
            case #selector(self.moveLeftAndModifySelection(_:)), #selector(self.moveBackwardAndModifySelection(_:)),
                #selector(self.moveRightAndModifySelection(_:)), #selector(self.moveForwardAndModifySelection(_:)):
                self.extendSelection(by: selector)
            case #selector(self.deleteBackward(_:)) where self.selectedRange().length == 0:
                if self.deleteFormatted() == false {
                    self.deleteBackwardAtCaret(by: selector)
                }
            case #selector(self.deleteForward(_:)) where self.selectedRange().length == 0:
                if self.openFold(endingAt: self.selectedRange().location) == false {
                    self.deleteCharacter(by: selector) { $0.character(after: $1) }
                }
            default:
                if NSStringFromSelector(selector).hasPrefix("delete") == true {
                    self.change {
                        super.doCommand(by: selector)
                    }
                }
                else {
                    super.doCommand(by: selector)
                }
        }
    }

    /// Moves the caret from hidden markup past the next character that shows; anywhere else AppKit moves it.
    private func move(by selector: Selector, to target: (HiddenText, Int) -> Int) -> Void {
        let selection = self.selectedRange()
        let text = self.hiddenText
        guard selection.length == 0, text.run(at: selection.location).length > 0 else {
            super.doCommand(by: selector)
            return
        }
        self.setSelectedRange(NSRange(location: target(text, selection.location), length: 0))
        self.scrollRangeToVisible(self.selectedRange())
    }

    /// Extends the selection until one more or one less character of it shows.
    private func extendSelection(by selector: Selector) -> Void {
        let text = self.hiddenText
        let visible = text.visibleLength(of: self.selectedRange())
        var previous: NSRange
        repeat {
            previous = self.selectedRange()
            super.doCommand(by: selector)
        } while self.selectedRange() != previous && text.visibleLength(of: self.selectedRange()) == visible
    }

    /// Backspace: at a heading's start it removes the stars, after a checkbox or a bullet all of that, and else the character that
    /// shows before the caret.
    private func deleteBackwardAtCaret(by selector: Selector) -> Void {
        let caret = self.selectedRange().location
        let text = self.hiddenText
        let stars = text.pieces(in: text.run(at: caret)).first { $0.markup.kind == .heading }?.range
        if let markup = stars ?? text.listMarkup(before: caret) {
            self.apply(HiddenText.Edit(range: markup, replacement: "", caret: markup.location))
        }
        else {
            self.deleteCharacter(by: selector) { $0.character(before: $1) }
        }
    }

    /// Deletes a character next to the caret, with the markup it leaves empty. Without markup there, AppKit does it.
    private func deleteCharacter(by selector: Selector, _ character: (HiddenText, Int) -> NSRange) -> Void {
        let text = self.hiddenText
        let caret = self.selectedRange().location
        let range = character(text, caret)
        guard self.selectTable(brokenByDeleting: range) == false else {
            return
        }
        if range.length > 0, let edit = self.editBesideDrawer(range, with: "") {
            self.apply(edit)
            return
        }
        let edit = text.edit(range, with: "")
        if text.run(at: caret).length == 0, edit.range == range {
            super.doCommand(by: selector)
        }
        else if range.length > 0 {
            self.apply(edit)
        }
    }

    // MARK: - Formats

    private var emphasis: EmphasisEdit {
        return EmphasisEdit(text: self.hiddenText.text.mutableString)
    }

    /// Turns a format on or off for the selection or the word at the caret, and between words for what is typed next. The format is that of
    /// the menu item.
    @objc internal func toggleFormat(_ sender: Any?) -> Void {
        guard let item = sender as? NSMenuItem, let format = item.representedObject as? TextFormat else {
            return
        }
        let selection = self.selectedRange()
        if let typing = self.formattedTyping {
            let formats = typing.formats.contains(format) == true ? typing.formats.filter { $0 != format } : typing.formats + [format]
            self.formattedTyping = formats.isEmpty == true ? nil : FormattedTyping(start: selection.location, formats: formats)
        }
        else if selection.length == 0, self.emphasis.hasTarget(in: selection) == false {
            self.startTyping(format)
        }
        else if let change = self.emphasis.toggle(format, in: selection) {
            self.apply(HiddenText.Edit(range: change.range, replacement: change.replacement, caret: change.selection.location))
            self.setSelectedRange(change.selection)
        }
        else {
            NSSound.beep()
        }
    }

    /// Asks the owner for a link to insert, if one can go here.
    @objc internal func insertLink(_ sender: Any?) -> Void {
        guard self.isEditable == true, self.takesFormats == true, self.hasMarkedText() == false else {
            return
        }
        guard self.linkPlace != nil else {
            NSSound.beep()
            return
        }
        self.scrollRangeToVisible(self.selectedRange())
        self.onInsertLink()
    }

    private var linkPlace: LinkEdit.Place? {
        return LinkEdit(text: self.hiddenText.text.mutableString).place(for: self.selectedRange())
    }

    /// A link that is about to be written, and the text and the selection it was asked for in.
    internal struct PendingLink {
        fileprivate let place: LinkEdit.Place
        fileprivate let title: String?
        fileprivate let text: NSString
        fileprivate let selection: NSRange
    }

    /// Where a link with this title would go now: at the caret, around the selection, or in place of the link that is there. Nil when none can.
    internal func pendingLink(title: String?) -> PendingLink? {
        guard self.isEditable == true, let place = self.linkPlace, LinkEdit.link(to: "x", title: title, at: place) != nil else {
            return nil
        }
        return PendingLink(place: place, title: title, text: NSString(string: self.string), selection: self.selectedRange())
    }

    /// Writes the link where it was asked for. Making its target can take a moment, so this returns false when the text or the selection is another one
    /// by now. Only the ID that a heading of the same note got for the link may have come in between.
    internal func insert(_ link: PendingLink, to target: String) -> Bool {
        let (range, inserted) = TextDifference.between(link.text, and: self.string as NSString)
        let isSame = range.length == 0 && (inserted.isEmpty == true || inserted.wholeMatch(of: /(?i)(?:[ \t]*:PROPERTIES:\s+)?[ \t]*:ID:[^\r\n]*\s+(?::END:\s*)?/) != nil)
        let shift = { (place: NSRange) in
            return place.location >= range.location ? NSRange(location: place.location + (inserted as NSString).length, length: place.length) : place
        }
        let place = LinkEdit.Place(range: shift(link.place.range), label: link.place.label)
        guard self.isEditable == true, isSame == true, self.selectedRange() == shift(link.selection), let written = LinkEdit.link(to: target, title: link.title, at: place) else {
            return false
        }
        self.apply(HiddenText.Edit(range: place.range, replacement: written, caret: place.range.location + (written as NSString).length))
        return true
    }

    /// Where the caret is on the screen, or the start of the selection; the top of the text when it doesn't show.
    internal var caretOnScreen: NSRect? {
        let caret = self.firstRect(forCharacterRange: NSRange(location: self.selectedRange().location, length: 0), actualRange: nil)
        guard caret.height == 0, let window = self.window else {
            return caret
        }
        let visible = self.visibleRect
        return window.convertToScreen(self.convert(NSRect(x: visible.minX + self.textContainerOrigin.x, y: visible.minY, width: 0, height: 20), to: nil))
    }

    /// Turns the selected lines into list items or checkboxes, or back into text. The menu item says which.
    @objc internal func toggleList(_ sender: Any?) -> Void {
        if let kind = (sender as? NSMenuItem)?.representedObject as? ListItemEdit.Kind {
            self.makeLines(kind)
        }
    }

    internal func makeLines(_ kind: ListItemEdit.Kind) -> Void {
        guard self.isEditable == true, self.takesFormats == true, self.hasMarkedText() == false else {
            return
        }
        guard let change = ListItemEdit(text: self.hiddenText.text.mutableString).toggle(kind, in: self.selectedRange()) else {
            NSSound.beep()
            return
        }
        self.apply(HiddenText.Edit(range: change.range, replacement: change.replacement, caret: change.selection.location))
        self.setSelectedRange(change.selection)
    }

    /// Between words, and only where org takes a marker.
    private func startTyping(_ format: TextFormat) -> Void {
        let caret = self.selectedRange().location
        let before = self.hiddenText.character(before: caret)
        if before.length == 0 || TextFormat.canOpen(after: Character(self.hiddenText.text.mutableString.substring(with: before))) == true {
            self.formattedTyping = FormattedTyping(start: caret, formats: [format])
        }
        else {
            NSSound.beep()
        }
    }

    /// Types into the format that is on. Returns whether it did; anything it doesn't take ends the format.
    private func typeFormatted(_ text: String) -> Bool {
        guard let typing = self.formattedTyping, typing.takes(text) == true else {
            self.formattedTyping = nil
            return false
        }
        if self.hasMarkedText() == true {
            // A composition, such as a dead key's, is done; its letter goes into the format instead.
            self.isTypingFormatted = true
            super.insertText("", replacementRange: self.markedRange())
            self.isTypingFormatted = false
        }
        self.replaceFormatted(typing, with: typing.typed + text)
        return true
    }

    /// Backspace in what was just typed in a format. Returns whether there was anything.
    private func deleteFormatted() -> Bool {
        guard let typing = self.formattedTyping, typing.typed.isEmpty == false else {
            return false
        }
        self.replaceFormatted(typing, with: String(typing.typed.dropLast()))
        return true
    }

    private func replaceFormatted(_ typing: FormattedTyping, with typed: String) -> Void {
        var changed = typing
        changed.typed = typed
        self.isTypingFormatted = true
        let range = NSRange(location: typing.start, length: (typing.source as NSString).length)
        self.apply(HiddenText.Edit(range: range, replacement: changed.source, caret: typing.start + (changed.source as NSString).length))
        self.isTypingFormatted = false
        self.formattedTyping = changed
    }

    /// Checks a format in the menu while the selection, or what is typed next, has it, and a kind of list while all selected lines are of it.
    override internal func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(self.insertLink(_:)) {
            return self.isEditable == true && self.takesFormats == true
        }
        if item.action == #selector(self.toggleList(_:)), let menuItem = item as? NSMenuItem, let kind = menuItem.representedObject as? ListItemEdit.Kind {
            let canChange = self.isEditable == true && self.takesFormats == true
            menuItem.state = canChange == true && ListItemEdit(text: self.hiddenText.text.mutableString).isOn(kind, in: self.selectedRange()) == true ? .on : .off
            return canChange
        }
        guard item.action == #selector(self.toggleFormat(_:)), let menuItem = item as? NSMenuItem, let format = menuItem.representedObject as? TextFormat else {
            return super.validateUserInterfaceItem(item)
        }
        let isOn = self.formattedTyping.map { $0.formats.contains(format) } ?? self.emphasis.isOn(format, in: self.selectedRange())
        menuItem.state = isOn == true && self.takesFormats == true ? .on : .off
        return self.isEditable == true && self.takesFormats == true
    }

    // MARK: - Moving headings and list items

    /// ⌥ with an arrow. ⌥↑ and ⌥↓ arrive as two commands each, a character and then a paragraph, so the keys are taken before they become
    /// commands.
    override internal func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.option, .command, .control, .shift])
        let directions: [NSEvent.SpecialKey: Outline.Direction] = [.upArrow: .up, .downArrow: .down, .leftArrow: .left, .rightArrow: .right]
        guard modifiers == .option, let direction = event.specialKey.flatMap({ directions[$0] }), self.moveEntry(direction) == true else {
            super.keyDown(with: event)
            return
        }
    }

    /// Moves the heading or list item at the caret, with everything below it, past the one before or after it, or changes its level. At the
    /// ends it stays.
    /// Returns false when the caret isn't in the line of either, where the keys do what they always do.
    internal func moveEntry(_ direction: Outline.Direction) -> Bool {
        guard self.isEditable == true, self.takesFormats == true, self.hasMarkedText() == false else {
            return false
        }
        let selection = self.selectedRange()
        let outline = Outline(self.hiddenText.text.mutableString)
        guard let entry = outline.entry(at: selection) else {
            return false
        }
        if let change = outline.moving(entry, direction, with: selection) {
            self.apply(HiddenText.Edit(range: change.range, replacement: change.replacement, caret: change.selection.location))
            self.setSelectedRange(change.selection)
        }
        return true
    }

    // MARK: - Folds

    /// Leaves the hidden lines out of the layout; the text storage keeps them.
    internal func textContentManager(_ textContentManager: NSTextContentManager, shouldEnumerate textElement: NSTextElement, options: NSTextContentManager.EnumerationOptions) -> Bool {
        guard self.folds.isEmpty == false || self.drawers.isEmpty == false, let place = textElement.elementRange?.location else {
            return true
        }
        let location = textContentManager.offset(from: textContentManager.documentRange.location, to: place)
        return self.folds.hidesLine(at: location) == false && self.drawers.hidesLine(at: location) == false
    }

    internal func textLayoutManager(_ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation, in textElement: NSTextElement) -> NSTextLayoutFragment {
        let offset = textLayoutManager.offset(from: textLayoutManager.documentRange.location, to: location)
        let isFolded = self.folds.isEmpty == false && self.folds.fold(withHeadingAt: offset) != nil
        return isFolded == true
            ? FoldedHeadingFragment(textElement: textElement, range: textElement.elementRange) : NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange)
    }

    /// Shows other folds. With the location of a heading, that stays where it is on the screen.
    internal func show(_ folds: Folds, keeping heading: Int? = nil) -> Void {
        let place = heading.map { self.top(ofLineAt: $0) - self.visibleRect.minY }
        self.staleLines += Self.difference(self.folds.shown, folds.shown).map(\.whole)
        self.folds = folds
        self.redrawStaleLines()
        if let heading = heading, let place = place {
            let top = self.top(ofLineAt: heading)
            self.textLayoutManager.map { $0.ensureLayout(for: $0.documentRange) }
            self.sizeToFit()
            self.scroll(NSPoint(x: self.visibleRect.minX, y: top - place))
        }
        self.setSelectedRange(self.selectedRange())
    }

    /// Keeps the folds and drawers with their headings while the text storage processes a change.
    internal func hiddenLinesFollow(_ edited: NSRange, changeInLength delta: Int) -> Void {
        let text = self.hiddenText.text.mutableString
        let folds = self.folds.following(edited, changeInLength: delta, in: text)
        self.staleLines += Self.difference(self.folds.shown, folds.shown).map(\.whole)
        self.folds = folds
        let old = self.drawers
        self.drawers = self.hidesDrawers == true ? old.following(edited, changeInLength: delta, in: text) : HeadingDrawers()
        if self.drawers != old {
            // Those that only moved look the same.
            let moved = Set(old.drawers.map { $0.hidden.location >= edited.location ? $0.hidden.location + delta : $0.hidden.location })
            self.staleLines += self.drawers.drawers.map(\.hidden).filter { moved.contains($0.location) == false }
        }
    }

    private static func difference(_ old: [Folds.Fold], _ new: [Folds.Fold]) -> [Folds.Fold] {
        return old.filter { new.contains($0) == false } + new.filter { old.contains($0) == false }
    }

    /// Lays out the lines that show now, or don't anymore. Only those: reporting more would lose the place the user reads.
    private func redrawStaleLines() -> Void {
        let stale = self.staleLines
        self.staleLines = []
        self.redraw(stale)
    }

    /// Changes much of the text, its look, or its width while the first line on the screen stays where it is. `place` says where a location is after the
    /// change.
    ///
    /// TextKit 2 only estimates the height of what it hasn't laid out. Styling the whole text or another width throws all of its layout away, and with the
    /// estimate the view gets lower, often by thousands of points, which would scroll it up, in a short note to its top.
    internal func keepingScrollPosition(place: (Int) -> Int = { $0 }, during change: () -> Void) -> Void {
        let scroll = self.scrollPlace
        change()
        if let scroll = scroll {
            self.scroll(to: ScrollPlace(line: place(scroll.line), part: scroll.part))
        }
    }

    /// The first line on the screen; nil at the top.
    internal var scrollPlace: ScrollPlace? {
        let start = self.visibleRect.minY
        let point = NSPoint(x: 0, y: start - self.textContainerOrigin.y)
        guard start > 0, let manager = self.textLayoutManager, let first = manager.textLayoutFragment(for: point), first.layoutFragmentFrame.height > 0 else {
            return nil
        }
        // Another font or width gives the paragraph another height, in which the same part of it is above the edge.
        let part = (point.y - first.layoutFragmentFrame.minY) / first.layoutFragmentFrame.height
        return ScrollPlace(line: manager.offset(from: manager.documentRange.location, to: first.rangeInElement.location), part: part)
    }

    /// Scrolls until this line is the first one on the screen, or as far as the text goes.
    internal func scroll(to place: ScrollPlace) -> Void {
        if let manager = self.textLayoutManager {
            manager.ensureLayout(for: manager.documentRange)
            // `scrollRangeToVisible(_:)` may still wait for a layout, which would leave the place again.
            manager.textViewportLayoutController.layoutViewport()
            // `sizeToFit()` doesn't make the view higher at once, and it can't scroll beyond its end.
            let height = manager.usageBoundsForTextContainer.maxY + 2 * self.textContainerInset.height
            self.setFrameSize(NSSize(width: self.frame.width, height: max(height, self.visibleRect.height)))
            let frame = self.frame(ofLineAt: place.line)
            let top = frame.minY + place.part * frame.height + self.textContainerOrigin.y
            // The view scrolls by whole pixels, and a line's start must not leave a bit of the one above.
            self.scroll(NSPoint(x: self.visibleRect.minX, y: place.part == 0 ? top.rounded(.up) : top))
            // Or the view would go back to its height from before, for a moment, when its scroll view changes its size next.
            manager.textViewportLayoutController.layoutViewport()
        }
    }

    private func top(ofLineAt location: Int) -> CGFloat {
        return self.frame(ofLineAt: location).minY
    }

    private func frame(ofLineAt location: Int) -> NSRect {
        var frame = NSRect.zero
        if let manager = self.textLayoutManager, let place = manager.location(manager.documentRange.location, offsetBy: location),
            let before = NSTextRange(location: manager.documentRange.location, end: place)
        {
            manager.ensureLayout(for: before)
            if let fragment = manager.textLayoutFragment(for: place) {
                frame = fragment.layoutFragmentFrame
            }
        }
        return frame
    }

    /// Folds or opens the heading in the caret's line, by its next level or with everything below it. Returns whether there is one.
    internal func toggleFold(wholeSection: Bool) -> Bool {
        let outline = Outline(self.hiddenText.text.mutableString)
        guard let heading = outline.entry(at: self.selectedRange()), heading.kind.isItem == false else {
            return false
        }
        self.show(
            wholeSection == true ? self.folds.togglingSection(of: heading, in: outline) : self.folds.togglingLevel(of: heading, in: outline), keeping: heading.range.location)
        return true
    }

    /// Opens a folded heading by its next level. Returns whether there was one.
    private func open(_ fold: Folds.Fold?) -> Bool {
        let outline = Outline(self.hiddenText.text.mutableString)
        guard let fold = fold, let heading = outline.heading(at: fold.heading.location) else {
            return false
        }
        self.show(self.folds.togglingLevel(of: heading, in: outline), keeping: heading.range.location)
        return true
    }

    private func openFold(endingAt location: Int) -> Bool {
        return self.folds.isEmpty == false && self.open(self.folds.fold(withHeadingAt: location).flatMap { $0.heading.upperBound == location ? $0 : nil })
    }

    /// Opens the folded heading whose badge is at a point of the view.
    internal func openFold(at point: NSPoint) -> Bool {
        let origin = self.textContainerOrigin
        let place = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        guard self.folds.isEmpty == false, let manager = self.textLayoutManager, let fragment = manager.textLayoutFragment(for: place) as? FoldedHeadingFragment,
            fragment.badge.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY).insetBy(dx: -4, dy: -4).contains(place) == true
        else {
            return false
        }
        return self.open(self.folds.fold(withHeadingAt: manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location)))
    }

    override internal func mouseDown(with event: NSEvent) {
        let point = self.convert(event.locationInWindow, from: nil)
        if let (link, location) = self.tableLink(at: point) {
            self.clicked(onLink: link, at: location)
        }
        else {
            self.openFold(at: point) == true ? () : super.mouseDown(with: event)
        }
    }

    /// AppKit doesn't know the links in a drawn table.
    override internal func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if self.tableLink(at: self.convert(event.locationInWindow, from: nil)) != nil {
            NSCursor.pointingHand.set()
        }
    }

    /// A new heading of the same level after a folded one with the caret at its end; a line there would be hidden at once. Returns whether
    /// the caret is there.
    internal func insertHeadingAfterFold() -> Bool {
        let selection = self.selectedRange()
        let text = self.hiddenText.text.mutableString
        guard selection.length == 0, let fold = self.folds.fold(withHeadingAt: selection.location), fold.heading.upperBound == selection.location else {
            return false
        }
        let stars = text.substring(with: fold.heading).prefix { $0 == "*" }
        let place = fold.hidden.upperBound
        let endsLine = text.substring(with: NSRange(location: place - 1, length: 1)) == "\n"
        self.apply(
            HiddenText.Edit(
                range: NSRange(location: place, length: 0), replacement: endsLine == true ? "\(stars) \n" : "\n\(stars) ", caret: place + stars.count + (endsLine == true ? 1 : 2)))
        return true
    }

    /// A selection that shows: no end of it is in lines that don't. Each goes on in the direction it came, so a selection takes a folded
    /// heading's lines, or a drawer, along or leaves all of them.
    private func outsideFolds(_ ranges: [NSValue]) -> [NSValue] {
        guard self.folds.isEmpty == false || self.drawers.isEmpty == false, ranges.count == 1, let range = ranges.first?.rangeValue, self.hasMarkedText() == false else {
            return ranges
        }
        let old = self.selectedRange()
        let start = self.outsideFolds(range.location, from: old.location, isCaret: range.length == 0)
        let end = range.length == 0 ? start : self.outsideFolds(range.upperBound, from: old.upperBound, isCaret: false)
        return [NSValue(range: NSRange(location: start, length: max(end - start, 0)))]
    }

    /// The lines that hide a location, and the one above them, which shows. A drawer in a fold is hidden with it.
    private func hiddenLines(at location: Int, in length: Int) -> (line: NSRange, hidden: NSRange)? {
        if let fold = self.folds.fold(hiding: location, in: length) {
            return (fold.heading, fold.hidden)
        }
        return self.drawers.drawer(hiding: location, in: length).map { ($0.line, $0.hidden) }
    }

    private func outsideFolds(_ location: Int, from old: Int, isCaret: Bool) -> Int {
        let length = self.hiddenText.text.length
        guard let (line, hidden) = self.hiddenLines(at: location, in: length) else {
            return location
        }
        // Everything up to the end of the text can be selected, but no caret shows there.
        return location < old || isCaret == true && hidden.upperBound == length ? line.upperBound : hidden.upperBound
    }

    // MARK: - Changes

    override internal func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        guard self.isMeasuring == false else {
            self.measured = replacementString.map { (affectedCharRange, $0) }
            return false
        }
        let isAllowed = super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
        // The end of an undone or redone change isn't reported.
        self.isChangingText = isAllowed == true && self.undoManager?.isUndoing != true && self.undoManager?.isRedoing != true
        return isAllowed
    }

    /// Runs a command without letting it change the text, and makes the change it asks for so that markup stays whole. A command that
    /// needs no adjusting runs again.
    private func change(_ command: () -> Void) -> Void {
        self.isMeasuring = true
        self.measured = nil
        command()
        self.isMeasuring = false
        // At the end of a folded heading a command would join it with a line that doesn't show, so it opens the heading instead.
        guard var change = self.measured, change.range.length == 0 || self.openFold(endingAt: change.range.location) == false else {
            return
        }
        guard change.replacement.isEmpty == false || self.selectTable(brokenByDeleting: change.range) == false else {
            return
        }
        let asked = change.replacement
        if self.isPasting == true, self.hidesDrawers == true {
            change.replacement = HeadingDrawers.removingIDs(from: asked, where: self.isKnownID)
        }
        if let edit = self.editBesideDrawer(change.range, with: change.replacement) {
            self.apply(edit)
            return
        }
        let text = self.hiddenText
        let edit = text.visibleLength(of: change.range) > 0 ? text.edit(change.range, with: change.replacement) : self.editOfMarkup(change, in: text)
        if edit.changes(change.range, with: asked) == true {
            self.apply(edit)
        }
        else {
            command()
        }
    }

    /// The change for a range in which nothing shows, such as from a heading's start back to the start of its line: a heading's stars go,
    /// and other markup stays.
    private func editOfMarkup(_ change: (range: NSRange, replacement: String), in text: HiddenText) -> HiddenText.Edit {
        let stars = text.pieces(in: change.range).first { $0.markup.kind == .heading }?.range
        let range = stars ?? NSRange(location: change.range.upperBound, length: 0)
        return HiddenText.Edit(range: range, replacement: change.replacement, caret: range.location + (change.replacement as NSString).length)
    }

    internal func apply(_ edit: HiddenText.Edit) -> Void {
        guard edit.range.length > 0 || edit.replacement.isEmpty == false else {
            return
        }
        self.breakUndoCoalescing()
        if self.shouldChangeText(in: edit.range, replacementString: edit.replacement) == true {
            self.textStorage?.replaceCharacters(in: edit.range, with: edit.replacement)
            self.didChangeText()
            self.isChangingText = true
            self.setSelectedRange(NSRange(location: edit.caret, length: 0))
            self.isChangingText = false
            self.followTyping()
            self.scrollRangeToVisible(self.selectedRange())
        }
        self.breakUndoCoalescing()
    }

    override internal func insertText(_ string: Any, replacementRange: NSRange) {
        let typed = (string as? NSAttributedString)?.string ?? "\(string)"
        if let table = self.selectedTable, replacementRange.location == NSNotFound || replacementRange == table, typed.isEmpty == false {
            self.insert(typed == "\n" ? "" : typed, below: table)
            return
        }
        if replacementRange.location == NSNotFound, self.typeFormatted(typed) == true {
            return
        }
        // Return names the caret's own place.
        let isAtCaret = replacementRange.location == NSNotFound || replacementRange == self.selectedRange()
        let range = isAtCaret == true ? self.selectedRange() : replacementRange
        guard self.hasMarkedText() == false else {
            super.insertText(string, replacementRange: replacementRange)
            return
        }
        let text = self.hiddenText
        let place = range.length > 0 || isAtCaret == false ? range : NSRange(location: text.insertion(of: typed, at: range.location), length: 0)
        if let edit = self.editBesideDrawer(place, with: typed) {
            self.apply(edit)
            return
        }
        if range.length > 0 {
            let edit = text.edit(range, with: typed)
            if edit.changes(range, with: typed) == true {
                self.apply(edit)
                return
            }
        }
        let location = isAtCaret == true && range.length == 0 && self.typedMarkupEnd != range.location ? text.insertion(of: typed, at: range.location) : range.location
        super.insertText(string, replacementRange: location == range.location ? replacementRange : NSRange(location: location, length: 0))
        if location != range.location {
            // The caret follows only an insertion at its own place.
            self.setSelectedRange(NSRange(location: location + (typed as NSString).length, length: 0))
        }
        let caret = self.selectedRange()
        if caret.length == 0, text.isHidden(at: caret.location - 1) == true, HiddenText.isMarker(typed) == true {
            self.typedMarkupEnd = caret.location
        }
    }

    /// A composition, such as a dead key's, starts where its letter will go.
    override internal func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        if let table = self.selectedTable, self.hasMarkedText() == false {
            self.insert("", below: table)
        }
        var place = replacementRange
        let selection = self.selectedRange()
        if self.hasMarkedText() == false, replacementRange.location == NSNotFound {
            let text = self.hiddenText
            if selection.length > 0, let edit = self.editBesideDrawer(selection, with: "") {
                self.apply(edit)
            }
            else if selection.length > 0, text.edit(selection, with: "x").changes(selection, with: "x") == true {
                self.apply(text.edit(selection, with: ""))
            }
            else if selection.length == 0, self.typedMarkupEnd != selection.location {
                let location = text.insertion(of: "x", at: selection.location)
                place = location == selection.location ? place : NSRange(location: location, length: 0)
            }
        }
        // A format that is on stays on for the letter to come.
        self.isTypingFormatted = true
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: place)
        self.isTypingFormatted = false
    }

    /// Cutting comes here too, after it copied the selection.
    override internal func delete(_ sender: Any?) {
        self.change {
            super.delete(sender)
        }
    }

    /// Pasting comes here, with or without formatting.
    override internal func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        var isRead = false
        self.isPasting = true
        defer { self.isPasting = false }
        self.change {
            isRead = super.readSelection(from: pboard, type: type)
        }
        return isRead
    }

    /// The source of what is selected, as it is copied; nil without a selection, or when nothing but white space is.
    internal var selectedSource: String? {
        let source = self.hiddenText.source(of: self.selectedRange())
        return source.allSatisfy(\.isWhitespace) == true ? nil : source
    }

    /// Copies the source of what is selected, with the markup of everything that is selected whole.
    override internal func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard Self.textTypes.contains(type) == true, self.selectedRanges.count == 1 else {
            return super.writeSelection(to: pboard, type: type)
        }
        return pboard.setString(self.hiddenText.source(of: self.selectedRange()), forType: type)
    }
}

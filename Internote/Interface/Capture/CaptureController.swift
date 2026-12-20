import AppKit

/// Runs the capture panel: the note's text, whose first line is the title, a context, and tags.
///
/// Escape hides the panel and keeps the draft for the next open; a save clears it. The context starts as the default context
/// from Settings, else the last one saved, unless the caller names one.
@MainActor
internal final class CaptureController: NSObject, NSTextViewDelegate, NSTokenFieldDelegate {
    internal static let checklistPrefix = "- [ ] "
    private static let checklistPrefixes = ["- [ ] ", "- [X] ", "- [x] "]
    private static let margin: CGFloat = 12

    internal let panel = CapturePanel()
    internal let textView = NSTextView(usingTextLayoutManager: true)
    internal let contextBox = NSComboBox()
    internal let tagField = NSTokenField()
    internal let statusLabel = NSTextField(labelWithString: "")
    /// Writes the draft; returns whether the note is on disk.
    internal var onSave: (CaptureDraft) async -> Bool = { _ in false }
    /// The contexts and tags to offer, read each time the panel opens.
    internal var suggestions: () async -> CaptureSuggestions = { CaptureSuggestions() }
    internal private(set) var saveTask: Task<Void, Never>?
    internal private(set) var suggestionTask: Task<Void, Never>?
    internal private(set) var tagSuggestions: [String] = []

    private let preferences: Preferences
    private let screens: any ScreenLocating
    private var isSaving = false

    internal init(preferences: Preferences, screens: any ScreenLocating, font: NSFont = NotesFontProvider.shared.readingFont(.standard, size: 20)) {
        self.preferences = preferences
        self.screens = screens
        super.init()
        self.configure(font: font)
        self.panel.onSave = { [weak self] in
            self?.save()
        }
        self.panel.onCancel = { [weak self] in
            self?.cancel()
        }
        self.panel.onToggleChecklist = { [weak self] in
            self?.toggleChecklist()
        }
        self.clear()
    }

    /// The panel's current content.
    internal var draft: CaptureDraft {
        return CaptureDraft(text: self.textView.string, context: self.contextBox.stringValue, tags: self.tagField.stringValue.split(separator: ",").map(String.init))
    }

    /// Where the panel opens: centered on the visible frame, as large as `CapturePanel.size` allows.
    internal static func frame(in visibleFrame: NSRect) -> NSRect {
        let width = min(CapturePanel.size.width, visibleFrame.width)
        let height = min(CapturePanel.size.height, visibleFrame.height)
        return NSRect(x: visibleFrame.midX - width / 2, y: visibleFrame.midY - height / 2, width: width, height: height).integral
    }

    // MARK: - Showing

    /// Opens the panel on the screen under the pointer with the draft as it was left, in `context` when given, without
    /// activating the app.
    internal func show(context: String? = nil) -> Void {
        if let context = context {
            self.contextBox.stringValue = context
        }
        self.statusLabel.stringValue = ""
        if let visibleFrame = self.screens.visibleFrameUnderPointer() {
            self.panel.setFrame(Self.frame(in: visibleFrame), display: false)
        }
        self.panel.orderFrontRegardless()
        self.panel.makeKey()
        self.panel.makeFirstResponder(self.textView)
        self.suggestionTask = Task { [weak self] in
            await self?.loadSuggestions()
        }
    }

    private func loadSuggestions() async -> Void {
        let suggestions = await self.suggestions()
        self.contextBox.removeAllItems()
        self.contextBox.addItems(withObjectValues: suggestions.contexts)
        self.tagSuggestions = suggestions.tags
    }

    // MARK: - Commands

    /// Writes the draft as a new note, then clears and hides the panel. An empty draft, or one already being saved, is left
    /// alone; a failed save keeps the panel open with a note.
    internal func save() -> Void {
        let draft = self.draft
        guard draft.isEmpty == false, self.isSaving == false else {
            return
        }
        self.isSaving = true
        self.saveTask = Task {
            let saved = await self.onSave(draft)
            self.isSaving = false
            if saved == true {
                self.preferences.lastCaptureContext = draft.trimmedContext ?? ""
                self.clear()
                self.panel.orderOut(nil)
            }
            else {
                self.statusLabel.stringValue = String(localized: "Internote couldn't save this note.")
            }
        }
    }

    /// Hides the panel and keeps the draft.
    internal func cancel() -> Void {
        self.panel.orderOut(nil)
    }

    /// Turns the line with the caret into a checklist item, or a checklist item back into plain text.
    internal func toggleChecklist() -> Void {
        let text = self.textView.string as NSString
        let selection = self.textView.selectedRange()
        let line = text.lineRange(for: NSRange(location: selection.location, length: 0))
        let lineText = text.substring(with: line)
        let existing = Self.checklistPrefixes.first { lineText.hasPrefix($0) }
        let range = NSRange(location: line.location, length: existing.map { ($0 as NSString).length } ?? 0)
        let replacement = existing == nil ? Self.checklistPrefix : ""
        if self.textView.shouldChangeText(in: range, replacementString: replacement) == true {
            self.textView.replaceCharacters(in: range, with: replacement)
            self.textView.didChangeText()
        }
        let shift = (replacement as NSString).length - range.length
        self.textView.setSelectedRange(NSRange(location: max(line.location, selection.location + shift), length: selection.length))
    }

    /// Empties the panel for the next note, starting in the default context.
    private func clear() -> Void {
        self.textView.string = ""
        self.tagField.objectValue = []
        let preferred = self.preferences.defaultCaptureContext
        self.contextBox.stringValue = preferred.isEmpty == true ? self.preferences.lastCaptureContext : preferred
    }

    // MARK: - Delegates

    /// Escape in the text view cancels instead of completing words.
    internal func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)) else {
            return false
        }
        self.cancel()
        return true
    }

    internal func tokenField(
        _ tokenField: NSTokenField, completionsForSubstring substring: String, indexOfToken tokenIndex: Int,
        indexOfSelectedItem selectedIndex: UnsafeMutablePointer<Int>?
    ) -> [Any]? {
        let prefix = substring.lowercased()
        return self.tagSuggestions.filter { $0.lowercased().hasPrefix(prefix) }
    }

    // MARK: - Layout

    private func configure(font: NSFont) -> Void {
        self.textView.font = font
        self.textView.isRichText = false
        self.textView.allowsUndo = true
        self.textView.isAutomaticQuoteSubstitutionEnabled = false
        self.textView.isAutomaticDashSubstitutionEnabled = false
        self.textView.textContainerInset = NSSize(width: 8, height: 8)
        self.textView.isVerticallyResizable = true
        self.textView.autoresizingMask = [.width]
        self.textView.delegate = self
        let scrollView = NSScrollView()
        scrollView.documentView = self.textView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        self.contextBox.placeholderString = String(localized: "Inbox")
        self.contextBox.completes = true
        self.tagField.placeholderString = String(localized: "Tags")
        self.tagField.delegate = self
        self.statusLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        self.statusLabel.textColor = .systemRed
        let hint = NSTextField(labelWithString: String(localized: "⌘↩ Save   ⌘L Checklist   Esc Close"))
        hint.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = .secondaryLabelColor
        let fields = NSStackView(views: [self.contextBox, self.tagField])
        fields.orientation = .horizontal
        let footer = NSStackView(views: [hint, self.statusLabel])
        footer.orientation = .horizontal
        let stack = NSStackView(views: [scrollView, fields, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: Self.margin, right: 0)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            fields.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: Self.margin),
            fields.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -Self.margin),
            footer.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: Self.margin),
            self.contextBox.widthAnchor.constraint(equalToConstant: 180)
        ])
        self.panel.contentView = content
    }
}

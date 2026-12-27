import AppKit

/// What is below the message in the AI popup: the attachments as chips, what will be sent, the answer, and what can be done with it.
@MainActor
internal final class AIQueryView: NSView {
    internal static let maximumAnswerHeight: CGFloat = 440
    private static let inset: CGFloat = 16

    internal let chipBar = ChipBarView(inset: AIQueryView.inset)
    /// Which model gets the message, and what goes along with it.
    internal let summaryLabel = AIQueryView.label()
    /// The titles that were left out.
    internal let leftOutLabel = AIQueryView.label()
    /// Without a width at first, like the scroll view it is in, whose width it takes from there on.
    internal let answerView = MarkupTextView(frame: .zero)
    internal let progress = NSProgressIndicator()
    /// How far the answer is, or why it isn't complete.
    internal let stateLabel = AIQueryView.label()
    internal let stopButton = AIQueryView.button(String(localized: "Stop  esc"), key: "", modifiers: [])
    internal let copyButton = AIQueryView.button(String(localized: "Copy  ⇧⌘C"), key: "c", modifiers: [.command, .shift])
    internal let insertButton = AIQueryView.button(String(localized: "Insert  ⌘↩"), key: "", modifiers: [])
    internal let saveButton = AIQueryView.button(String(localized: "New Note  ⇧⌘N"), key: "n", modifiers: [.command, .shift])
    internal let answerScroll = NSScrollView()
    private let footer = NSStackView()
    private let stack = NSStackView()
    private var answerHeight: NSLayoutConstraint?

    override internal init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.leftOutLabel.textColor = .systemOrange
        self.answerView.isEditable = false
        self.answerView.isRichText = false
        self.answerView.drawsBackground = false
        self.answerView.margins = NSSize(width: Self.inset - 5, height: 12)
        self.answerView.isVerticallyResizable = true
        self.answerView.autoresizingMask = [.width]
        self.answerView.setAccessibilityLabel(String(localized: "Answer"))
        self.answerScroll.documentView = self.answerView
        self.answerScroll.drawsBackground = false
        self.answerScroll.hasVerticalScroller = true
        self.answerScroll.autohidesScrollers = true
        self.progress.style = .spinning
        self.progress.controlSize = .small
        self.footer.setViews([self.progress, self.stateLabel], in: .leading)
        self.footer.setViews([self.stopButton, self.copyButton, self.insertButton, self.saveButton], in: .trailing)
        self.footer.spacing = 8
        let labels = NSStackView(views: [self.summaryLabel, self.leftOutLabel])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 2
        labels.edgeInsets = NSEdgeInsets(top: 0, left: Self.inset, bottom: 10, right: Self.inset)
        self.footer.edgeInsets = NSEdgeInsets(top: 8, left: Self.inset, bottom: 10, right: Self.inset)
        self.stack.orientation = .vertical
        self.stack.alignment = .leading
        self.stack.spacing = 0
        self.stack.translatesAutoresizingMaskIntoConstraints = false
        for view in [Self.separator(), self.chipBar, labels, Self.separator(), self.answerScroll, Self.separator(), self.footer] {
            self.stack.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: self.stack.widthAnchor).isActive = true
        }
        self.addSubview(self.stack)
        // Where the screen has no room for all of it, the answer gets less high.
        let height = self.answerScroll.heightAnchor.constraint(equalToConstant: 0)
        height.priority = PopupPanel.flexiblePriority
        self.answerHeight = height
        NSLayoutConstraint.activate([
            height, self.stack.topAnchor.constraint(equalTo: self.topAnchor), self.stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            self.stack.trailingAnchor.constraint(equalTo: self.trailingAnchor), self.stack.bottomAnchor.constraint(equalTo: self.bottomAnchor)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    private static func label() -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    /// A button that says its key. Those without a key of their own share it with the panel.
    private static func button(_ title: String, key: String, modifiers: NSEvent.ModifierFlags) -> NSButton {
        let button = NSButton(title: title, target: nil, action: nil)
        button.controlSize = .small
        button.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        button.keyEquivalent = key
        button.keyEquivalentModifierMask = modifiers
        // The message keeps the focus.
        button.refusesFirstResponder = true
        return button
    }

    private static func separator() -> NSBox {
        let separator = NSBox()
        separator.boxType = .separator
        return separator
    }

    /// Whether the answer and what belongs to it shows; before the first question there is none.
    internal var hasAnswer = false {
        didSet {
            for view in self.stack.arrangedSubviews.suffix(4) {
                view.isHidden = self.hasAnswer == false
            }
        }
    }

    /// The height everything needs, with the answer as high as it is, up to a limit from which it scrolls.
    internal func measure() -> CGFloat {
        var height: CGFloat = 0
        if self.hasAnswer == true, let manager = self.answerView.textLayoutManager {
            manager.ensureLayout(for: manager.documentRange)
            height = manager.usageBoundsForTextContainer.height + 2 * self.answerView.margins.height
        }
        self.answerHeight?.constant = min(height.rounded(.up), Self.maximumAnswerHeight)
        return self.stack.fittingSize.height
    }
}

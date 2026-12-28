import AppKit

/// A panel that hangs from a button of the main window by a triangle, as popovers do: a field on top, and below it whatever belongs to
/// what is typed there.
///
/// It isn't an `NSPopover`, which would center itself under the button and so reach far out of the window.
///
/// It is a child of the main window, so it moves with it, and the main window stays the main one. The menu's shortcuts still reach that
/// window through the responder chain; those that would change the note behind the panel, or close its tab, end here.
@MainActor
internal final class PopupPanel: NSPanel {
    internal static let width: CGFloat = 840
    internal static let fieldHeight: CGFloat = 40
    /// From the window's left edge to the panel.
    internal static let inset: CGFloat = 12
    internal static let cornerRadius: CGFloat = 10
    internal static let arrowSize = NSSize(width: 30, height: 12)
    /// For the height of what may be cut when the panel is lower than it. Anything stronger than AppKit's hold on a window's size makes
    /// the window higher instead, and then its shape no longer fits it.
    internal static let flexiblePriority = NSLayoutConstraint.Priority.defaultLow

    internal let field = NSTextField()
    /// The field's own editor, so it can be followed while the user types.
    internal let editor = NSTextView(usingTextLayoutManager: true)
    /// Below the field, as high as `contentHeight` says.
    internal let content = NSView()
    internal var onClose: () -> Void = {}
    /// ⌘↩
    internal var onCommandReturn: () -> Void = {}
    /// ⇧⌘↩
    internal var onShiftCommandReturn: () -> Void = {}
    private let background = NSVisualEffectView()
    /// What the triangle points at.
    private weak var anchor: NSView?
    internal var contentHeight: CGFloat {
        didSet {
            if self.contentHeight != oldValue {
                self.place()
            }
        }
    }

    internal init(title: String, symbol: String, contentHeight: CGFloat) {
        self.contentHeight = contentHeight
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.arrowSize.height + Self.fieldHeight + contentHeight), styleMask: [.borderless], backing: .buffered, defer: true
        )
        self.title = title
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.editor.isFieldEditor = true
        self.editor.isRichText = false
        // A correction would change names and operators.
        self.editor.isAutomaticSpellingCorrectionEnabled = false
        self.editor.isContinuousSpellCheckingEnabled = false
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        icon.contentTintColor = .secondaryLabelColor
        self.field.font = NSFont.systemFont(ofSize: 14)
        self.field.placeholderString = title
        self.field.isBordered = false
        self.field.drawsBackground = false
        self.field.focusRingType = .none
        self.field.usesSingleLineMode = true
        self.field.cell?.isScrollable = true
        self.field.isAutomaticTextCompletionEnabled = false
        self.field.setAccessibilityLabel(title)
        let background = self.background
        background.material = .popover
        background.state = .active
        for view in [icon, self.field, self.content] {
            view.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: background.leadingAnchor, constant: 24),
            icon.centerYAnchor.constraint(equalTo: self.field.centerYAnchor),
            self.field.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 40),
            self.field.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -16),
            self.field.centerYAnchor.constraint(equalTo: background.topAnchor, constant: Self.arrowSize.height + Self.fieldHeight / 2),
            self.content.topAnchor.constraint(equalTo: background.topAnchor, constant: Self.arrowSize.height + Self.fieldHeight),
            self.content.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            self.content.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            self.content.bottomAnchor.constraint(equalTo: background.bottomAnchor)
        ])
        self.contentView = background
    }

    /// A borderless window doesn't take the keyboard by itself.
    override internal var canBecomeKey: Bool {
        return true
    }

    override internal func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        return self.editor
    }

    // MARK: - Showing

    /// Whether the panel is attached to a window; unlike `isVisible`, this doesn't depend on that window being on screen.
    internal var isShown: Bool {
        return self.parent != nil
    }

    /// Where the panel goes: with the tip of its triangle at the bottom of the anchor, along the left side of the window, and inside the
    /// visible part of the screen, for which its content gets less high. Without a screen, nothing limits it.
    internal static func frame(contentHeight: CGFloat, under anchor: NSRect, over window: NSRect, in visibleFrame: NSRect?) -> NSRect {
        let visibleFrame = visibleFrame ?? .infinite
        let fixedHeight = Self.arrowSize.height + Self.fieldHeight
        let room = max(anchor.minY - visibleFrame.minY - fixedHeight, 0)
        let height = fixedHeight + min(contentHeight, room)
        let x = max(min(window.minX + Self.inset, visibleFrame.maxX - Self.width), visibleFrame.minX)
        return NSRect(x: x, y: anchor.minY - height, width: Self.width, height: height).integral
    }

    /// Puts the panel under its anchor, also after the window changed its size.
    internal func place() -> Void {
        guard let parent = self.parent, let anchor = self.anchor else {
            return
        }
        let target = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let frame = Self.frame(contentHeight: self.contentHeight, under: target, over: parent.frame, in: parent.screen?.visibleFrame)
        self.background.maskImage = Self.mask(size: frame.size, arrowAt: target.midX - frame.minX)
        self.setFrame(frame, display: true)
        self.invalidateShadow()
    }

    /// The shape of the panel: a rounded rectangle with a triangle on top, whose tip is this far from the left. It has the panel's size,
    /// since a visual effect view doesn't stretch an image with a triangle correctly.
    internal static func mask(size: NSSize, arrowAt tip: CGFloat) -> NSImage {
        let radius = Self.cornerRadius
        let arrow = Self.arrowSize
        let half = arrow.width / 2
        let tip = min(max(tip, radius + half), size.width - radius - half)
        return NSImage(size: size, flipped: false) { rect in
            let top = rect.maxY - arrow.height
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: rect.width, height: top), xRadius: radius, yRadius: radius).fill()
            // The sides rise from the edge in a curve and meet in a round tip.
            let path = NSBezierPath()
            path.move(to: NSPoint(x: tip - half, y: top))
            path.curve(to: NSPoint(x: tip - 2, y: rect.maxY - 1), controlPoint1: NSPoint(x: tip - half * 0.55, y: top), controlPoint2: NSPoint(x: tip - half * 0.45, y: rect.maxY - 3.5))
            path.curve(to: NSPoint(x: tip + 2, y: rect.maxY - 1), controlPoint1: NSPoint(x: tip - 1, y: rect.maxY), controlPoint2: NSPoint(x: tip + 1, y: rect.maxY))
            path.curve(to: NSPoint(x: tip + half, y: top), controlPoint1: NSPoint(x: tip + half * 0.45, y: rect.maxY - 3.5), controlPoint2: NSPoint(x: tip + half * 0.55, y: top))
            path.line(to: NSPoint(x: tip + half, y: top - 1))
            path.line(to: NSPoint(x: tip - half, y: top - 1))
            path.close()
            path.fill()
            return true
        }
    }

    /// Opens the panel under a view of the window with the whole text of the field selected, so typing starts over and an arrow key keeps it.
    internal func show(over window: NSWindow, under anchor: NSView) -> Void {
        self.anchor = anchor
        window.addChildWindow(self, ordered: .above)
        // A window that just opened hasn't placed its views yet.
        window.layoutIfNeeded()
        self.place()
        self.makeKeyAndOrderFront(nil)
        self.field.selectText(nil)
    }

    /// Closes the panel and gives the keyboard back to the window.
    internal func dismiss() -> Void {
        let window = self.parent
        window?.removeChildWindow(self)
        self.orderOut(nil)
        window?.makeKey()
    }

    // MARK: - Commands

    override internal func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.numericPad)
        guard event.type == .keyDown, modifiers.subtracting(.shift) == .command, let key = event.charactersIgnoringModifiers, ["\r", "\u{3}"].contains(key) == true else {
            return super.performKeyEquivalent(with: event)
        }
        // A key that is held down answers one question, not the next one too.
        if event.isARepeat == false {
            modifiers.contains(.shift) == true ? self.onShiftCommandReturn() : self.onCommandReturn()
        }
        return true
    }

    override internal func cancelOperation(_ sender: Any?) {
        self.onClose()
    }

    override internal func performClose(_ sender: Any?) {
        self.onClose()
    }

    /// File › Close Tab closes the panel before any tab.
    @objc internal func closeTab(_ sender: Any?) -> Void {
        self.onClose()
    }

    /// The formats of the Format menu would go to the note behind the panel, so they stop here, where they are never enabled.
    @objc internal func toggleFormat(_ sender: Any?) -> Void {}

    override internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        return menuItem.action == #selector(self.toggleFormat(_:)) ? false : super.validateMenuItem(menuItem)
    }
}

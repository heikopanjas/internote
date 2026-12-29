import AppKit

/// A panel that hangs from a button of a window by a triangle, as popovers do, or from a place in its text, above which it can stand too.
///
/// It isn't an `NSPopover`, which would center itself under the button and so reach far out of the window.
///
/// It is a child of the window, so it moves with it, and the main window stays the main one. The menu's shortcuts still reach that
/// window through the responder chain; those that would change the note behind the panel, or close its tab, end here.
@MainActor
internal class PopupPanel: NSPanel {
    /// From the window's left edge to the panel.
    internal static let inset: CGFloat = 12
    internal static let cornerRadius: CGFloat = 10
    internal static let arrowSize = NSSize(width: 30, height: 12)
    /// For the height of what may be cut when the panel is lower than it. Anything stronger than AppKit's hold on a window's size makes
    /// the window higher instead, and then its shape no longer fits it.
    internal static let flexiblePriority = NSLayoutConstraint.Priority.defaultLow

    /// Above the content, always as high as `headHeight`.
    internal let head = NSView()
    /// Below the head, as high as `contentHeight` says.
    internal let content = NSView()
    internal var onClose: () -> Void = {}
    /// ⌘↩
    internal var onCommandReturn: () -> Void = {}
    /// ⇧⌘↩
    internal var onShiftCommandReturn: () -> Void = {}
    private let background = NSVisualEffectView()
    /// What the triangle points at, on the screen.
    private var target: () -> NSRect? = { nil }
    /// Whether the panel stands above its target.
    internal private(set) var isAbove = false
    /// The most height the content had since the panel opened above its target. It stays that high, or what is on top would move with every change.
    private var highest: CGFloat = 0
    private var headTop = NSLayoutConstraint()
    private var contentBottom = NSLayoutConstraint()
    private let width: CGFloat
    private let headHeight: CGFloat
    internal var contentHeight: CGFloat {
        didSet {
            if self.contentHeight != oldValue {
                self.place()
            }
        }
    }

    /// A floating popup belongs to a floating panel over other apps: a click on it doesn't activate the app, and it is on every space.
    internal init(title: String, width: CGFloat, headHeight: CGFloat = 0, contentHeight: CGFloat, isFloating: Bool = false) {
        self.width = width
        self.headHeight = headHeight
        self.contentHeight = contentHeight
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: width, height: Self.arrowSize.height + headHeight + contentHeight),
            styleMask: isFloating == true ? [.borderless, .nonactivatingPanel] : [.borderless], backing: .buffered, defer: true)
        if isFloating == true {
            self.isFloatingPanel = true
            self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        }
        self.title = title
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        let background = self.background
        background.material = .popover
        background.state = .active
        for view in [self.head, self.content] {
            view.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: background.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: background.trailingAnchor)
            ])
        }
        self.headTop = self.head.topAnchor.constraint(equalTo: background.topAnchor, constant: Self.arrowSize.height)
        self.contentBottom = self.content.bottomAnchor.constraint(equalTo: background.bottomAnchor)
        NSLayoutConstraint.activate([
            self.headTop, self.contentBottom,
            self.head.heightAnchor.constraint(equalToConstant: headHeight),
            self.content.topAnchor.constraint(equalTo: self.head.bottomAnchor)
        ])
        self.contentView = background
    }

    /// A borderless window doesn't take the keyboard by itself.
    override internal var canBecomeKey: Bool {
        return true
    }

    // MARK: - Showing

    /// Whether the panel is attached to a window; unlike `isVisible`, this doesn't depend on that window being on screen.
    internal var isShown: Bool {
        return self.parent != nil
    }

    /// Where the panel goes: with the tip of its triangle at the bottom of the anchor, along the left side of the window, and inside the
    /// visible part of the screen, for which its content gets less high. Without a screen, nothing limits it. `isAbove` puts it on top of the anchor.
    internal static func frame(
        width: CGFloat, headHeight: CGFloat, contentHeight: CGFloat, under anchor: NSRect, over window: NSRect, in visibleFrame: NSRect?, isAbove: Bool = false
    ) -> NSRect {
        let visibleFrame = visibleFrame ?? .infinite
        let fixedHeight = Self.arrowSize.height + headHeight
        let room = max((isAbove == true ? visibleFrame.maxY - anchor.maxY : anchor.minY - visibleFrame.minY) - fixedHeight, 0)
        let height = fixedHeight + min(contentHeight, room)
        let x = max(min(window.minX + Self.inset, visibleFrame.maxX - width), visibleFrame.minX)
        return NSRect(x: x, y: isAbove == true ? anchor.maxY : anchor.minY - height, width: width, height: height).integral
    }

    /// Puts the panel under its anchor, also after the window changed its size.
    internal func place() -> Void {
        guard let parent = self.parent, let target = self.target() else {
            return
        }
        self.highest = max(self.highest, self.contentHeight)
        let frame = Self.frame(
            width: self.width, headHeight: self.headHeight, contentHeight: self.isAbove == true ? self.highest : self.contentHeight, under: target, over: parent.frame,
            in: parent.screen?.visibleFrame,
            isAbove: self.isAbove)
        self.background.maskImage = Self.mask(size: frame.size, arrowAt: target.midX - frame.minX, isAbove: self.isAbove)
        self.setFrame(frame, display: true)
        self.invalidateShadow()
    }

    /// The shape of the panel: a rounded rectangle with a triangle on top, whose tip is this far from the left. It has the panel's size,
    /// since a visual effect view doesn't stretch an image with a triangle correctly.
    internal static func mask(size: NSSize, arrowAt tip: CGFloat, isAbove: Bool = false) -> NSImage {
        let radius = Self.cornerRadius
        let arrow = Self.arrowSize
        let half = arrow.width / 2
        let tip = min(max(tip, radius + half), size.width - radius - half)
        return NSImage(size: size, flipped: false) { rect in
            let top = rect.maxY - arrow.height
            if isAbove == true {
                // The same shape upside down.
                let transform = NSAffineTransform()
                transform.translateX(by: 0, yBy: rect.height)
                transform.scaleX(by: 1, yBy: -1)
                transform.concat()
            }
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

    /// Opens the panel under a view of the window.
    internal func show(over window: NSWindow, under anchor: NSView) -> Void {
        self.show(over: window, isAbove: false) { [weak window, weak anchor] in
            return window.flatMap { window in anchor.map { window.convertToScreen($0.convert($0.bounds, to: nil)) } }
        }
    }

    /// Opens the panel at a place on the screen, which can move with the window. It stands above it when there is more room, and not enough below for
    /// this much content. It stays on that side while it shows.
    internal func show(over window: NSWindow, at place: @escaping () -> NSRect?, needing height: CGFloat) -> Void {
        let needed = Self.arrowSize.height + self.headHeight + height
        let isAbove = place().flatMap { target in
            return window.screen.map { target.minY - $0.visibleFrame.minY < min(needed, $0.visibleFrame.maxY - target.maxY) }
        }
        self.show(over: window, isAbove: isAbove == true, at: place)
    }

    private func show(over window: NSWindow, isAbove: Bool, at place: @escaping () -> NSRect?) -> Void {
        self.target = place
        self.isAbove = isAbove
        self.highest = 0
        self.headTop.constant = isAbove == true ? 0 : Self.arrowSize.height
        self.contentBottom.constant = isAbove == true ? -Self.arrowSize.height : 0
        window.addChildWindow(self, ordered: .above)
        // A window that just opened hasn't placed its views yet.
        window.layoutIfNeeded()
        self.place()
        self.makeKeyAndOrderFront(nil)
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
    @objc internal func toggleList(_ sender: Any?) -> Void {}
    @objc internal func insertLink(_ sender: Any?) -> Void {}

    override internal func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        return [#selector(self.toggleFormat(_:)), #selector(self.toggleList(_:)), #selector(self.insertLink(_:))].contains(menuItem.action) == true
            ? false : super.validateMenuItem(menuItem)
    }
}

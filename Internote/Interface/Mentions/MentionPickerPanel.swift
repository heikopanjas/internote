import AppKit

/// The mention picker's window: a small list like a menu, attached to the window of the text. It never becomes key, so the
/// text keeps the focus, and never activates the app, so it works in the capture panel over other apps.
@MainActor
internal final class MentionPickerPanel: NSPanel {
    internal static let width: CGFloat = 260
    internal static let rowHeight: CGFloat = 24
    internal static let maximumRows = 8
    internal static let padding: CGFloat = 5
    /// The space between the line and the list.
    internal static let gap: CGFloat = 4

    internal static let cornerRadius: CGFloat = 8
    /// Rounds the background's corners and with them the window's shadow; a corner radius on the view's layer leaves both square.
    internal static let mask: NSImage = {
        let side = 2 * MentionPickerPanel.cornerRadius + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: MentionPickerPanel.cornerRadius, yRadius: MentionPickerPanel.cornerRadius).fill()
            return true
        }
        let inset = MentionPickerPanel.cornerRadius
        image.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        image.resizingMode = .stretch
        return image
    }()

    internal let tableView = MentionTableView()

    internal init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.rowHeight), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.level = .popUpMenu
        self.tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name")))
        self.tableView.headerView = nil
        self.tableView.style = .plain
        self.tableView.backgroundColor = .clear
        self.tableView.rowHeight = Self.rowHeight
        self.tableView.intercellSpacing = .zero
        self.tableView.refusesFirstResponder = true
        self.tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let scrollView = NSScrollView()
        scrollView.documentView = self.tableView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        let background = NSVisualEffectView()
        background.material = .menu
        background.state = .active
        background.maskImage = Self.mask
        background.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: background.topAnchor, constant: Self.padding),
            scrollView.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -Self.padding),
            scrollView.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: Self.padding),
            scrollView.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -Self.padding)
        ])
        self.contentView = background
    }

    /// Whether the list is attached to a window; unlike `isVisible`, this doesn't depend on that window being on screen.
    internal var isShown: Bool {
        return self.parent != nil
    }

    /// Where the list goes: under the anchor, or above it when there is no room below, inside the visible part of the screen.
    /// Without a screen, nothing limits it.
    internal static func frame(rows: Int, under anchor: NSRect, in visibleFrame: NSRect?) -> NSRect {
        let visibleFrame = visibleFrame ?? .infinite
        let size = NSSize(width: Self.width, height: CGFloat(min(rows, Self.maximumRows)) * Self.rowHeight + 2 * Self.padding)
        let below = anchor.minY - Self.gap - size.height
        let y = below < visibleFrame.minY ? anchor.maxY + Self.gap : below
        let x = max(min(anchor.minX - Self.padding, visibleFrame.maxX - size.width), visibleFrame.minX)
        return NSRect(origin: NSPoint(x: x, y: y), size: size).integral
    }

    internal func show(rows: Int, under anchor: NSRect, of window: NSWindow) -> Void {
        self.setFrame(Self.frame(rows: rows, under: anchor, in: window.screen?.visibleFrame), display: true)
        self.tableView.sizeLastColumnToFit()
        if self.parent !== window {
            window.addChildWindow(self, ordered: .above)
        }
        self.invalidateShadow()
    }

    internal func dismiss() -> Void {
        self.parent?.removeChildWindow(self)
        self.orderOut(nil)
    }
}

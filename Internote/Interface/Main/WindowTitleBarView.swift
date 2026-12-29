import AppKit

/// A title bar drawn by the app to Rex's measurements, since a toolbar can't match them: a standard toolbar is 38 points high and dims its
/// content in inactive windows. The main window, the New Note panel, and the Help window have one each.
///
/// The bar is 38.5 points of #F8F8F8 with a 0.5-point #E7E7E7 hairline below, or another paper tone (`PaperTone`). The first button is where
/// Rex has its stacked-window symbol, centered 101 points from the window's left edge, and the others follow to its right. The bar lies in the
/// window's content, under a transparent system title bar without a title, so only the window buttons are the system's. Dragging the bar moves
/// the window.
@MainActor
internal class WindowTitleBarView: NSView {
    internal static let height: CGFloat = 38.5
    internal static let separatorHeight: CGFloat = 0.5
    internal static let symbolCenter: CGFloat = 101
    /// From one symbol's center to the next one's.
    internal static let symbolSpacing: CGFloat = 30
    /// The center of the window buttons, from the window's top and left edges; they are 20 points apart.
    internal static let windowButtonCenter: CGFloat = 19.75
    /// The center of the symbols, from the window's top edge.
    private static let symbolMiddle: CGFloat = 20.5

    /// The window's name, where the main window has its tabs, in their font; empty there.
    internal let titleLabel: NSTextField
    private let separator = TitleBarSeparatorView()
    internal var tone = PaperTone.white {
        didSet {
            self.needsDisplay = true
            self.separator.tone = self.tone
        }
    }
    /// Moves the window with the mouse; a seam so tests never start the system's drag loop.
    internal var drag: (NSEvent) -> Void = { event in
        event.window?.performDrag(with: event)
    }

    internal init(buttons: [TitleBarButton], title: String = "") {
        self.titleLabel = NSTextField(labelWithString: title)
        super.init(frame: NSRect(x: 0, y: 0, width: 600, height: Self.height + Self.separatorHeight))
        self.wantsLayer = true
        self.titleLabel.font = NSFont.systemFont(ofSize: 13)
        self.titleLabel.textColor = NoteTabBarView.dimmedTextColor
        let separator = self.separator
        for view in buttons + [self.titleLabel, separator] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.addSubview(view)
        }
        for (index, button) in buttons.enumerated() {
            NSLayoutConstraint.activate([
                button.centerXAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.symbolCenter + CGFloat(index) * Self.symbolSpacing),
                button.centerYAnchor.constraint(equalTo: self.topAnchor, constant: Self.symbolMiddle),
                button.widthAnchor.constraint(equalToConstant: TitleBarButton.size.width),
                button.heightAnchor.constraint(equalToConstant: TitleBarButton.size.height)
            ])
        }
        NSLayoutConstraint.activate([
            self.heightAnchor.constraint(equalToConstant: Self.height + Self.separatorHeight),
            self.titleLabel.centerXAnchor.constraint(equalTo: self.centerXAnchor),
            self.titleLabel.centerYAnchor.constraint(equalTo: self.topAnchor, constant: Self.windowButtonCenter),
            separator.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: Self.separatorHeight)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// Makes room for the bar in a window: its content reaches to the top edge, under a system title bar that doesn't show.
    internal static func prepare(_ window: NSWindow) -> Void {
        window.styleMask.insert(.fullSizeContentView)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
    }

    /// Moves the window buttons to Rex's places: centered `windowButtonCenter` points from the top and the left edge, 20 points apart.
    /// AppKit puts them back when it lays the title bar out again, so this runs after each change.
    internal static func placeButtons(of window: NSWindow) -> Void {
        for (index, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            if let button = window.standardWindowButton(kind), let container = button.superview {
                let center = NSPoint(x: Self.windowButtonCenter + CGFloat(index) * 20, y: container.bounds.height - Self.windowButtonCenter)
                button.setFrameOrigin(NSPoint(x: center.x - button.frame.width / 2, y: center.y - button.frame.height / 2))
            }
        }
    }

    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.backgroundColor = self.tone.titleBar.cgColor
    }

    /// The bar handles its own clicks, so it can tell a drag from a double-click.
    override internal var mouseDownCanMoveWindow: Bool {
        return false
    }

    override internal func mouseDown(with event: NSEvent) {
        self.drag(event)
    }
}

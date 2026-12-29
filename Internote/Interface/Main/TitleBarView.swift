import AppKit

/// The window's title bar, drawn by the app to Rex's measurements, since a toolbar can't match them: a standard toolbar is
/// 38 points high and dims its content in inactive windows.
///
/// The bar is 38.5 points of #F8F8F8 with a 0.5-point #E7E7E7 hairline below, or another paper tone (`PaperTone`). It holds the button that shows and hides the
/// sidebar, where Rex has its stacked-window symbol, centered 101 points from the window's left edge, the buttons for a note's
/// properties and for structured and AI queries to its right, and the tab track, as far from the last button as Rex's is from its symbol and 4 points from the
/// top. The window buttons are placed by `MainWindowController`, centered 19.75
/// points from the top. Dragging the bar moves the window and a double-click does what the system setting says.
@MainActor
internal final class TitleBarView: NSView {
    internal static let height: CGFloat = 38.5
    internal static let separatorHeight: CGFloat = 0.5
    internal static let symbolCenter: CGFloat = 101
    /// From one symbol's center to the next one's.
    internal static let symbolSpacing: CGFloat = 30
    internal static let trackStart: CGFloat = 126 + 3 * TitleBarView.symbolSpacing
    internal static let trackTop: CGFloat = 4
    /// The center of the window buttons, from the window's top and left edges; they are 20 points apart.
    internal static let windowButtonCenter: CGFloat = 19.75

    /// Filled while the sidebar shows.
    internal let sidebarButton = TitleBarButton(symbol: "square.stack.3d.up", label: String(localized: "Show or Hide the Sidebar"))
    /// Filled while its popup shows, like the two for queries.
    internal let propertiesButton = TitleBarButton.properties()
    internal let queryButton = TitleBarButton(symbol: "rectangle.stack", label: String(localized: "Structured Queries"))
    internal let aiQueryButton = TitleBarButton(symbol: "sparkles.rectangle.stack", label: String(localized: "AI Queries"))
    internal let tabBar: NoteTabBarView
    private let separator = TitleBarSeparatorView()
    internal var paper = PaperSettings() {
        didSet {
            self.needsDisplay = true
            self.separator.tone = self.paper.titleBar
            self.tabBar.paper = self.paper
        }
    }
    /// Moves the window with the mouse; a seam so tests never start the system's drag loop.
    internal var drag: (NSEvent) -> Void = { event in
        event.window?.performDrag(with: event)
    }
    /// The system setting for a double-click on a title bar: `Maximize`, `Minimize`, or `None`.
    internal var doubleClickAction: () -> String? = {
        return UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
    }

    internal init(tabBar: NoteTabBarView) {
        self.tabBar = tabBar
        super.init(frame: NSRect(x: 0, y: 0, width: 600, height: Self.height + Self.separatorHeight))
        self.wantsLayer = true
        self.sidebarButton.isFilled = true
        let separator = self.separator
        let buttons = [self.sidebarButton, self.propertiesButton, self.queryButton, self.aiQueryButton]
        for view in buttons + [tabBar, separator] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.addSubview(view)
        }
        for (index, button) in buttons.enumerated() {
            NSLayoutConstraint.activate([
                button.centerXAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.symbolCenter + CGFloat(index) * Self.symbolSpacing),
                button.centerYAnchor.constraint(equalTo: self.topAnchor, constant: Self.trackTop + NoteTabBarView.height / 2 + 0.5),
                button.widthAnchor.constraint(equalToConstant: TitleBarButton.size.width),
                button.heightAnchor.constraint(equalToConstant: TitleBarButton.size.height)
            ])
        }
        NSLayoutConstraint.activate([
            self.heightAnchor.constraint(equalToConstant: Self.height + Self.separatorHeight),
            tabBar.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.trackStart),
            tabBar.topAnchor.constraint(equalTo: self.topAnchor, constant: Self.trackTop),
            tabBar.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor, constant: -12),
            separator.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: self.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: Self.separatorHeight)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.backgroundColor = self.paper.titleBar.titleBar.cgColor
    }

    /// The bar handles its own clicks, so it can tell a drag from a double-click.
    override internal var mouseDownCanMoveWindow: Bool {
        return false
    }

    override internal func mouseDown(with event: NSEvent) {
        guard event.clickCount == 2 else {
            self.drag(event)
            return
        }
        switch self.doubleClickAction() {
            case "Minimize":
                self.window?.performMiniaturize(nil)
            case "None":
                break
            default:
                self.window?.performZoom(nil)
        }
    }
}

/// The hairline below the title bar.
@MainActor
internal final class TitleBarSeparatorView: NSView {
    internal var tone = PaperTone.white {
        didSet {
            self.needsDisplay = true
        }
    }

    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.backgroundColor = self.tone.hairline.cgColor
    }
}

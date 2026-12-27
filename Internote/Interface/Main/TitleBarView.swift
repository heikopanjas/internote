import AppKit

/// The window's title bar, drawn by the app to Rex's measurements, since a toolbar can't match them: a standard toolbar is
/// 38 points high and dims its content in inactive windows.
///
/// The bar is 38.5 points of #F8F8F8 with a 0.5-point #E7E7E7 hairline below. It holds the button that shows and hides the
/// sidebar, where Rex has its stacked-window symbol, centered 101 points from the window's left edge, the buttons for structured
/// and AI queries to its right, and the tab track, as far from the last button as Rex's is from its symbol and 4 points from the
/// top. The window buttons are placed by `MainWindowController`, centered 19.75
/// points from the top. Dragging the bar moves the window and a double-click does what the system setting says.
@MainActor
internal final class TitleBarView: NSView {
    internal static let height: CGFloat = 38.5
    internal static let separatorHeight: CGFloat = 0.5
    internal static let symbolCenter: CGFloat = 101
    /// From one symbol's center to the next one's.
    internal static let symbolSpacing: CGFloat = 30
    internal static let trackStart: CGFloat = 126 + 2 * TitleBarView.symbolSpacing
    internal static let trackTop: CGFloat = 4
    /// The center of the window buttons, from the window's top and left edges; they are 20 points apart.
    internal static let windowButtonCenter: CGFloat = 19.75

    /// Rex's #F8F8F8 in light mode.
    internal static let backgroundColor = NoteTabBarView.gray(light: 0xF8, dark: 0x2B)
    /// Rex's #E7E7E7 hairline in light mode.
    internal static let separatorColor = NoteTabBarView.gray(light: 0xE7, dark: 0x10)

    internal let sidebarButton = TitleBarView.button(label: String(localized: "Show or Hide the Sidebar"))
    internal let queryButton = TitleBarView.button(label: String(localized: "Structured Queries"))
    internal let aiQueryButton = TitleBarView.button(label: String(localized: "AI Queries"))
    internal let tabBar: NoteTabBarView
    /// Whether the sidebar shows; its button is filled then.
    internal var isSidebarVisible = true {
        didSet {
            self.updateSidebarButton()
        }
    }
    /// Whether the popup for structured queries shows; its button is filled then.
    internal var isQueryVisible = false {
        didSet {
            self.updateQueryButtons()
        }
    }
    /// Whether the popup for AI queries shows; its button is filled then.
    internal var isAIQueryVisible = false {
        didSet {
            self.updateQueryButtons()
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
        self.updateSidebarButton()
        self.updateQueryButtons()
        let separator = TitleBarSeparatorView()
        let buttons = [self.sidebarButton, self.queryButton, self.aiQueryButton]
        for view in buttons + [tabBar, separator] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.addSubview(view)
        }
        for (index, button) in buttons.enumerated() {
            NSLayoutConstraint.activate([
                button.centerXAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.symbolCenter + CGFloat(index) * Self.symbolSpacing),
                button.centerYAnchor.constraint(equalTo: self.topAnchor, constant: Self.trackTop + NoteTabBarView.height / 2 + 0.5),
                button.widthAnchor.constraint(equalToConstant: 28),
                button.heightAnchor.constraint(equalToConstant: 28)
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

    /// A button that is only a symbol, with its label as a tooltip and for assistive apps.
    private static func button(label: String) -> NSButton {
        let button = NSButton()
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = NoteTabBarView.dimmedTextColor
        button.toolTip = label
        button.setAccessibilityLabel(label)
        // With keyboard navigation on, the button would get the focus, and its ring, whenever the focus has nowhere else to go.
        button.refusesFirstResponder = true
        return button
    }

    private func updateSidebarButton() -> Void {
        let name = self.isSidebarVisible == true ? "square.stack.3d.up.fill" : "square.stack.3d.up"
        self.sidebarButton.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    private func updateQueryButtons() -> Void {
        for (button, name, isFilled) in [(self.queryButton, "rectangle.stack", self.isQueryVisible), (self.aiQueryButton, "sparkles.rectangle.stack", self.isAIQueryVisible)] {
            button.image = NSImage(systemSymbolName: isFilled == true ? "\(name).fill" : name, accessibilityDescription: nil)
        }
    }

    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.backgroundColor = Self.backgroundColor.cgColor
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
    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.backgroundColor = TitleBarView.separatorColor.cgColor
    }
}

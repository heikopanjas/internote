import AppKit

/// The window's title bar, drawn by the app to Rex's measurements, since a toolbar can't match them: a standard toolbar is
/// 38 points high and dims its content in inactive windows.
///
/// The bar is 38.5 points of #F8F8F8 with a 0.5-point #E7E7E7 hairline below. It holds Rex's stacked-window symbol, here
/// showing and hiding the sidebar, centered 100.5 points from the window's left edge, and the tab track, starting 126
/// points from it and 4 points from the top. The window buttons are placed by `MainWindowController`, centered 19.75
/// points from the top. Dragging the bar moves the window and a double-click does what the system setting says.
@MainActor
internal final class TitleBarView: NSView {
    internal static let height: CGFloat = 38.5
    internal static let separatorHeight: CGFloat = 0.5
    internal static let symbolCenter: CGFloat = 101
    internal static let trackStart: CGFloat = 126
    internal static let trackTop: CGFloat = 4
    /// The center of the window buttons, from the window's top and left edges; they are 20 points apart.
    internal static let windowButtonCenter: CGFloat = 19.75

    /// Rex's #F8F8F8 in light mode.
    internal static let backgroundColor = NoteTabBarView.gray(light: 0xF8, dark: 0x2B)
    /// Rex's #E7E7E7 hairline in light mode.
    internal static let separatorColor = NoteTabBarView.gray(light: 0xE7, dark: 0x10)

    internal let sidebarButton = NSButton()
    internal let tabBar: NoteTabBarView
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
        self.sidebarButton.image = NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: String(localized: "Show or Hide the Sidebar"))
        self.sidebarButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        self.sidebarButton.imagePosition = .imageOnly
        self.sidebarButton.isBordered = false
        self.sidebarButton.contentTintColor = NoteTabBarView.dimmedTextColor
        self.sidebarButton.toolTip = String(localized: "Show or Hide the Sidebar")
        // With keyboard navigation on, the button would get the focus, and its ring, whenever the focus has nowhere else to go.
        self.sidebarButton.refusesFirstResponder = true
        let separator = TitleBarSeparatorView()
        for view in [self.sidebarButton, tabBar, separator] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            self.addSubview(view)
        }
        NSLayoutConstraint.activate([
            self.heightAnchor.constraint(equalToConstant: Self.height + Self.separatorHeight),
            self.sidebarButton.centerXAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.symbolCenter),
            self.sidebarButton.centerYAnchor.constraint(equalTo: self.topAnchor, constant: Self.trackTop + NoteTabBarView.height / 2 + 0.5),
            self.sidebarButton.widthAnchor.constraint(equalToConstant: 28),
            self.sidebarButton.heightAnchor.constraint(equalToConstant: 28),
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

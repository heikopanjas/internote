import AppKit

/// The main window's title bar: the button that shows and hides the sidebar, the ones for a note's properties and for structured and AI queries, the
/// arrows back and forward, and the tab track, as far from the last button as Rex's is from its symbol and 4 points from the top. A double-click does
/// what the system setting says.
@MainActor
internal final class TitleBarView: WindowTitleBarView {
    internal static let trackStart: CGFloat = 126 + 5 * TitleBarView.symbolSpacing
    internal static let trackTop: CGFloat = 4

    /// Filled while the sidebar shows.
    internal let sidebarButton = TitleBarButton(symbol: "square.stack.3d.up", label: String(localized: "Show or Hide the Sidebar"))
    /// Filled while its popup shows, like the two for queries.
    internal let propertiesButton = TitleBarButton.properties()
    internal let queryButton = TitleBarButton(symbol: "rectangle.stack", label: String(localized: "Structured Queries"))
    internal let aiQueryButton = TitleBarButton(symbol: "sparkles.rectangle.stack", label: String(localized: "AI Queries"))
    /// Dimmed while the active tab has nowhere to go.
    internal let backButton = TitleBarButton(symbol: "chevron.backward", label: String(localized: "Back"))
    internal let forwardButton = TitleBarButton(symbol: "chevron.forward", label: String(localized: "Forward"))
    internal let tabBar: NoteTabBarView
    internal var paper = PaperSettings() {
        didSet {
            self.tone = self.paper.titleBar
            self.tabBar.paper = self.paper
        }
    }
    /// The system setting for a double-click on a title bar: `Maximize`, `Minimize`, or `None`.
    internal var doubleClickAction: () -> String? = {
        return UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
    }

    internal init(tabBar: NoteTabBarView) {
        self.tabBar = tabBar
        super.init(buttons: [self.sidebarButton, self.propertiesButton, self.queryButton, self.aiQueryButton, self.backButton, self.forwardButton])
        self.sidebarButton.isFilled = true
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(tabBar)
        NSLayoutConstraint.activate([
            tabBar.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.trackStart),
            tabBar.topAnchor.constraint(equalTo: self.topAnchor, constant: Self.trackTop),
            tabBar.trailingAnchor.constraint(lessThanOrEqualTo: self.trailingAnchor, constant: -12)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal func mouseDown(with event: NSEvent) {
        guard event.clickCount == 2 else {
            super.mouseDown(with: event)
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

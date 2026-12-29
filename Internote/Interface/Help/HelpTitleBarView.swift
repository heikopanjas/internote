import AppKit

/// The title bar of the Help window, which looks like the main window's.
@MainActor
internal final class HelpTitleBarView: WindowTitleBarView {
    internal let contentsButton = TitleBarButton(symbol: "list.bullet", label: String(localized: "Contents"))
    /// Dimmed while there is nowhere to go, like the next one.
    internal let backButton = TitleBarButton(symbol: "chevron.backward", label: String(localized: "Back"))
    internal let forwardButton = TitleBarButton(symbol: "chevron.forward", label: String(localized: "Forward"))

    internal init() {
        super.init(buttons: [self.contentsButton, self.backButton, self.forwardButton], title: String(localized: "Internote Help"))
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}

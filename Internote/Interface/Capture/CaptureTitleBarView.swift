import AppKit

/// The title bar of the New Note panel, which looks like the main window's.
@MainActor
internal final class CaptureTitleBarView: WindowTitleBarView {
    /// Opens the draft's properties; filled while its popup shows.
    internal let propertiesButton = TitleBarButton.properties()

    internal init() {
        super.init(buttons: [self.propertiesButton], title: String(localized: "New Note"))
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}

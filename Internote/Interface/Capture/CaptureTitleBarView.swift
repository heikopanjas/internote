import AppKit

/// The title bar of the New Note panel, which looks like the main window's: the button for the draft's properties, and the panel's name where the
/// main window has its tabs, in their font.
@MainActor
internal final class CaptureTitleBarView: WindowTitleBarView {
    /// Filled while its popup shows.
    internal let propertiesButton = TitleBarButton.properties()
    internal let titleLabel = NSTextField(labelWithString: String(localized: "New Note"))

    internal init() {
        super.init(buttons: [self.propertiesButton])
        self.titleLabel.font = NSFont.systemFont(ofSize: 13)
        self.titleLabel.textColor = NoteTabBarView.dimmedTextColor
        self.titleLabel.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.titleLabel)
        NSLayoutConstraint.activate([
            self.titleLabel.centerXAnchor.constraint(equalTo: self.centerXAnchor),
            self.titleLabel.centerYAnchor.constraint(equalTo: self.topAnchor, constant: Self.windowButtonCenter)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }
}

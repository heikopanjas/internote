import AppKit

/// The About tab: the app's name, version, and copyright, and Sparkle's update controls. About Internote in the app menu opens it.
@MainActor
internal final class AboutSettingsViewController: NSViewController, SettingsPane {
    private static let iconSide: CGFloat = 64

    internal let checkForUpdatesButton = NSButton(title: String(localized: "Check for Updates…"), target: nil, action: nil)
    internal let automaticChecksCheckbox = NSButton(
        checkboxWithTitle: String(localized: "Automatically check for updates"), target: nil, action: nil)
    internal let automaticDownloadsCheckbox = NSButton(
        checkboxWithTitle: String(localized: "Automatically download and install updates"), target: nil, action: nil)
    internal let developmentNote = SettingsLayout.note(String(localized: "Development builds do not check for updates."))

    private let info: AppInfo
    private let updater: any UpdaterControlling
    private let updatesEnabled: Bool

    /// `updatesEnabled` is false in Debug builds, where the updater never starts.
    internal init(info: AppInfo, updater: any UpdaterControlling, updatesEnabled: Bool) {
        self.info = info
        self.updater = updater
        self.updatesEnabled = updatesEnabled
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var paneTitle: String {
        return String(localized: "About")
    }

    internal var paneSymbolName: String {
        return "info.circle"
    }

    override internal func loadView() {
        self.checkForUpdatesButton.target = self
        self.checkForUpdatesButton.action = #selector(self.checkForUpdates(_:))
        // Sparkle reports whether a check can start now, for example not while one runs.
        self.checkForUpdatesButton.bind(.enabled, to: self.updater, withKeyPath: "canCheckForUpdates")
        self.automaticChecksCheckbox.target = self
        self.automaticChecksCheckbox.action = #selector(self.automaticChecksToggled(_:))
        self.automaticDownloadsCheckbox.target = self
        self.automaticDownloadsCheckbox.action = #selector(self.automaticDownloadsToggled(_:))
        self.developmentNote.isHidden = self.updatesEnabled

        let icon = NSImageView()
        icon.image = NSImage(named: NSImage.applicationIconName)
        icon.imageScaling = .scaleProportionallyUpOrDown
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: Self.iconSide), icon.heightAnchor.constraint(equalToConstant: Self.iconSide)
        ])
        let name = NSTextField(labelWithString: self.info.name)
        name.font = NSFont.boldSystemFont(ofSize: 18)
        let version = NSTextField(labelWithString: self.info.versionLine)
        version.isSelectable = true
        let copyright = SettingsLayout.note(self.info.copyright)
        let details = NSStackView(views: [name, version, copyright])
        details.orientation = .vertical
        details.alignment = .leading
        details.spacing = 2

        let grid = SettingsLayout.grid([
            [icon, details],
            [SettingsLayout.label(String(localized: "Updates:")), self.checkForUpdatesButton],
            [NSGridCell.emptyContentView, self.automaticChecksCheckbox],
            [NSGridCell.emptyContentView, self.automaticDownloadsCheckbox],
            [NSGridCell.emptyContentView, self.developmentNote]
        ])
        grid.row(at: 0).yPlacement = .center
        grid.row(at: 0).rowAlignment = .none
        grid.row(at: 4).isHidden = self.updatesEnabled
        SettingsLayout.startGroup(at: 1, in: grid)
        self.view = SettingsLayout.container(for: grid, isCentered: true)
        self.refresh()
    }

    /// Reads Sparkle's own stored settings, so the checkboxes and Sparkle's permission prompt never disagree.
    internal func refresh() -> Void {
        if self.isViewLoaded == false {
            return
        }
        let checksAutomatically = self.updater.automaticallyChecksForUpdates
        self.automaticChecksCheckbox.state = (checksAutomatically == true) ? .on : .off
        self.automaticDownloadsCheckbox.state = (self.updater.automaticallyDownloadsUpdates == true) ? .on : .off
        self.automaticChecksCheckbox.isEnabled = self.updatesEnabled
        // Sparkle downloads on its own only during automatic checks.
        self.automaticDownloadsCheckbox.isEnabled = self.updatesEnabled == true && checksAutomatically == true
    }

    @objc internal func checkForUpdates(_ sender: Any?) -> Void {
        self.updater.checkForUpdates()
    }

    @objc internal func automaticChecksToggled(_ sender: NSButton) -> Void {
        self.updater.automaticallyChecksForUpdates = sender.state == .on
        self.refresh()
    }

    @objc internal func automaticDownloadsToggled(_ sender: NSButton) -> Void {
        self.updater.automaticallyDownloadsUpdates = sender.state == .on
        self.refresh()
    }
}

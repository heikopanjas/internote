import AppKit
import KeyboardShortcuts

/// The General tab: the notes folder, the capture shortcut, where the New Note panel shows its shortcuts, and automatic updates.
@MainActor
internal final class GeneralSettingsViewController: NSViewController, SettingsPane {
    internal let folderLabel = NSTextField(labelWithString: "")
    internal let changeFolderButton = NSButton(title: String(localized: "Change…"), target: nil, action: nil)
    internal let folderErrorLabel = SettingsLayout.note("")
    internal let shortcutRecorder = KeyboardShortcuts.RecorderCocoa(for: .capture)
    internal let hintsPopUp = NSPopUpButton()
    internal let automaticChecksCheckbox = NSButton(checkboxWithTitle: String(localized: "Automatically check for updates"), target: nil, action: nil)
    internal let automaticDownloadsCheckbox = NSButton(checkboxWithTitle: String(localized: "Automatically download and install updates"), target: nil, action: nil)
    internal let developmentNote = SettingsLayout.note(String(localized: "Development builds do not check for updates."))
    /// Called after the place of the New Note panel's shortcuts was changed and stored.
    internal var onHintsChange: () -> Void = {}
    /// Called with the new notes folder once it was chosen and stored.
    internal var onFolderChange: (URL) -> Void = { _ in }

    private var grid: NSGridView?
    private let notesFolder: NotesFolder
    private let chooser: FolderChooser
    private let preferences: Preferences
    private let updater: any UpdaterControlling
    private let updatesEnabled: Bool

    internal init(notesFolder: NotesFolder, chooser: FolderChooser, preferences: Preferences, updater: any UpdaterControlling, updatesEnabled: Bool) {
        self.notesFolder = notesFolder
        self.chooser = chooser
        self.preferences = preferences
        self.updater = updater
        self.updatesEnabled = updatesEnabled
        super.init(nibName: nil, bundle: nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    internal var paneTitle: String {
        return String(localized: "General")
    }

    internal var paneSymbolName: String {
        return "gearshape"
    }

    override internal func loadView() {
        self.folderLabel.lineBreakMode = .byTruncatingMiddle
        self.changeFolderButton.target = self
        self.changeFolderButton.action = #selector(self.changeFolder(_:))
        self.folderErrorLabel.textColor = .systemRed
        self.hintsPopUp.addItems(withTitles: CaptureHints.allCases.map(\.displayName))
        self.hintsPopUp.target = self
        self.hintsPopUp.action = #selector(self.hintsChanged(_:))
        self.automaticChecksCheckbox.target = self
        self.automaticChecksCheckbox.action = #selector(self.automaticChecksToggled(_:))
        self.automaticDownloadsCheckbox.target = self
        self.automaticDownloadsCheckbox.action = #selector(self.automaticDownloadsToggled(_:))
        let grid = SettingsLayout.grid([
            [SettingsLayout.label(String(localized: "Notes Folder:")), self.folderLabel],
            [NSGridCell.emptyContentView, self.changeFolderButton],
            [NSGridCell.emptyContentView, self.folderErrorLabel],
            [SettingsLayout.label(String(localized: "Capture Shortcut:")), self.shortcutRecorder],
            [SettingsLayout.label(String(localized: "Shortcuts in New Note:")), self.hintsPopUp],
            [SettingsLayout.label(String(localized: "Updates:")), self.automaticChecksCheckbox],
            [NSGridCell.emptyContentView, self.automaticDownloadsCheckbox],
            [NSGridCell.emptyContentView, self.developmentNote]
        ])
        SettingsLayout.startGroup(at: 3, in: grid)
        SettingsLayout.startGroup(at: 5, in: grid)
        grid.row(at: 7).isHidden = self.updatesEnabled
        self.grid = grid
        self.view = SettingsLayout.container(for: grid, isCentered: true)
        self.showFolderError(nil)
        self.refresh()
    }

    internal func refresh() -> Void {
        if self.isViewLoaded == false {
            return
        }
        switch self.notesFolder.resolve() {
            case .chosen(let url):
                self.folderLabel.stringValue = (url.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
            case .missing:
                self.folderLabel.stringValue = String(localized: "The notes folder can no longer be found.")
            case .notChosen:
                self.folderLabel.stringValue = String(localized: "No folder chosen")
        }
        self.folderLabel.toolTip = self.folderLabel.stringValue
        self.hintsPopUp.selectItem(withTitle: self.preferences.captureHints.displayName)
        self.showUpdateSettings()
    }

    /// Shows Sparkle's own stored settings, which its question at the second launch changes too.
    private func showUpdateSettings() -> Void {
        let checksAutomatically = self.updater.automaticallyChecksForUpdates
        self.automaticChecksCheckbox.state = (checksAutomatically == true) ? .on : .off
        self.automaticChecksCheckbox.isEnabled = self.updatesEnabled
        self.automaticDownloadsCheckbox.state = (self.updater.automaticallyDownloadsUpdates == true) ? .on : .off
        // Sparkle downloads on its own only after an automatic check.
        self.automaticDownloadsCheckbox.isEnabled = self.updatesEnabled == true && checksAutomatically == true
    }

    @objc internal func automaticChecksToggled(_ sender: Any?) -> Void {
        self.updater.automaticallyChecksForUpdates = self.automaticChecksCheckbox.state == .on
        self.showUpdateSettings()
    }

    @objc internal func automaticDownloadsToggled(_ sender: Any?) -> Void {
        self.updater.automaticallyDownloadsUpdates = self.automaticDownloadsCheckbox.state == .on
        self.showUpdateSettings()
    }

    @objc internal func hintsChanged(_ sender: Any?) -> Void {
        for hints in CaptureHints.allCases where hints.displayName == self.hintsPopUp.titleOfSelectedItem {
            self.preferences.captureHints = hints
        }
        self.onHintsChange()
    }

    @objc internal func changeFolder(_ sender: Any?) -> Void {
        guard let window = self.view.window else {
            return
        }
        self.chooser.chooseFolder(for: window) { [weak self] url in
            self?.useFolder(url)
        }
    }

    internal func useFolder(_ url: URL?) -> Void {
        guard let url = url else {
            return
        }
        do {
            try self.notesFolder.choose(url)
            self.showFolderError(nil)
            self.onFolderChange(url)
        }
        catch {
            self.showFolderError(String(localized: "Internote cannot use this folder: \(error.localizedDescription)"))
        }
        self.refresh()
    }

    private func showFolderError(_ message: String?) -> Void {
        self.folderErrorLabel.stringValue = message ?? ""
        self.folderErrorLabel.isHidden = (message == nil)
        self.grid?.cell(for: self.folderErrorLabel)?.row?.isHidden = (message == nil)
    }
}

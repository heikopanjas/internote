import AppKit
import KeyboardShortcuts

/// The General tab: the notes folder and the capture shortcut.
@MainActor
internal final class GeneralSettingsViewController: NSViewController, SettingsPane {
    internal let folderLabel = NSTextField(labelWithString: "")
    internal let changeFolderButton = NSButton(title: String(localized: "Change…"), target: nil, action: nil)
    internal let folderErrorLabel = SettingsLayout.note("")
    internal let shortcutRecorder = KeyboardShortcuts.RecorderCocoa(for: .capture)
    /// Called with the new notes folder once it was chosen and stored.
    internal var onFolderChange: (URL) -> Void = { _ in }

    private var grid: NSGridView?
    private let notesFolder: NotesFolder
    private let chooser: FolderChooser

    internal init(notesFolder: NotesFolder, chooser: FolderChooser) {
        self.notesFolder = notesFolder
        self.chooser = chooser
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
        let grid = SettingsLayout.grid([
            [SettingsLayout.label(String(localized: "Notes Folder:")), self.folderLabel],
            [NSGridCell.emptyContentView, self.changeFolderButton],
            [NSGridCell.emptyContentView, self.folderErrorLabel],
            [SettingsLayout.label(String(localized: "Capture Shortcut:")), self.shortcutRecorder]
        ])
        SettingsLayout.startGroup(at: 3, in: grid)
        self.grid = grid
        self.view = SettingsLayout.container(for: grid)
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

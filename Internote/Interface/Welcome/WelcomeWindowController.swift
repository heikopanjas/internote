import AppKit

/// The window that asks for the notes folder before anything else opens: at the first start, and whenever the folder's bookmark
/// no longer resolves. It cannot be closed; the user chooses a folder or quits.
@MainActor
internal final class WelcomeWindowController: NSObject {
    internal enum Reason: Equatable {
        case firstStart
        case folderMissing
    }

    internal let window: NSWindow
    internal let titleLabel = NSTextField(labelWithString: String(localized: "Welcome to Internote"))
    internal let messageLabel = NSTextField(wrappingLabelWithString: "")
    internal let errorLabel = NSTextField(wrappingLabelWithString: "")
    internal let chooseButton = NSButton(title: String(localized: "Choose Notes Folder…"), target: nil, action: nil)
    internal let quitButton = NSButton(title: String(localized: "Quit"), target: nil, action: nil)
    /// Called with the folder once it was chosen and stored.
    internal var onFolderChosen: (URL) -> Void = { _ in }

    private let content = NSView()
    private let notesFolder: NotesFolder
    private let chooser: FolderChooser
    private let application: any ApplicationActivating
    private let terminator: any ApplicationTerminating

    internal static let width: CGFloat = 480
    internal static let margin: CGFloat = 24

    internal init(
        notesFolder: NotesFolder, chooser: FolderChooser, application: any ApplicationActivating, terminator: any ApplicationTerminating
    ) {
        self.notesFolder = notesFolder
        self.chooser = chooser
        self.application = application
        self.terminator = terminator
        self.window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        super.init()
        self.window.isReleasedWhenClosed = false
        self.window.title = String(localized: "Internote")
        self.layOutContent()
        self.window.contentView = self.content
        self.window.setContentSize(self.content.fittingSize)
    }

    private func layOutContent() -> Void {
        self.titleLabel.font = NSFont.systemFont(ofSize: NSFont.systemFontSize * 1.6, weight: .semibold)
        self.errorLabel.textColor = .systemRed
        self.errorLabel.isHidden = true
        self.chooseButton.target = self
        self.chooseButton.action = #selector(self.chooseFolder(_:))
        self.chooseButton.keyEquivalent = "\r"
        self.quitButton.target = self
        self.quitButton.action = #selector(self.quit(_:))
        let buttons = NSStackView(views: [self.quitButton, self.chooseButton])
        buttons.orientation = .horizontal
        let stack = NSStackView(views: [self.titleLabel, self.messageLabel, self.errorLabel, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.setCustomSpacing(20, after: self.errorLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.content.addSubview(stack)
        let textWidth = Self.width - 2 * Self.margin
        self.messageLabel.preferredMaxLayoutWidth = textWidth
        self.errorLabel.preferredMaxLayoutWidth = textWidth
        NSLayoutConstraint.activate([
            self.content.widthAnchor.constraint(equalToConstant: Self.width),
            stack.topAnchor.constraint(equalTo: self.content.topAnchor, constant: Self.margin),
            stack.bottomAnchor.constraint(equalTo: self.content.bottomAnchor, constant: -Self.margin),
            stack.leadingAnchor.constraint(equalTo: self.content.leadingAnchor, constant: Self.margin),
            stack.trailingAnchor.constraint(equalTo: self.content.trailingAnchor, constant: -Self.margin),
            buttons.trailingAnchor.constraint(equalTo: stack.trailingAnchor)
        ])
    }

    internal func show(_ reason: Reason) -> Void {
        switch reason {
            case .firstStart:
                self.messageLabel.stringValue = String(
                    localized: "Internote keeps every note as an org file in a folder you choose. Emacs, git, and backups can use the same folder.")
            case .folderMissing:
                self.messageLabel.stringValue = String(localized: "Internote cannot find your notes folder anymore. Choose it again to continue.")
        }
        self.errorLabel.isHidden = true
        self.window.setContentSize(self.content.fittingSize)
        self.window.center()
        self.application.activate()
        self.window.makeKeyAndOrderFront(nil)
    }

    @objc internal func chooseFolder(_ sender: Any?) -> Void {
        self.chooser.chooseFolder(for: self.window) { [weak self] url in
            self?.useFolder(url)
        }
    }

    internal func useFolder(_ url: URL?) -> Void {
        guard let url = url else {
            return
        }
        do {
            try self.notesFolder.choose(url)
        }
        catch {
            self.errorLabel.stringValue = String(localized: "Internote cannot use this folder: \(error.localizedDescription)")
            self.errorLabel.isHidden = false
            return
        }
        self.window.orderOut(nil)
        self.onFolderChosen(url)
    }

    @objc internal func quit(_ sender: Any?) -> Void {
        self.terminator.terminate(sender)
    }
}

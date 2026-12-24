import AppKit

/// The banner above an open note that isn't saved: its file changed on disk under unsaved edits, or couldn't be written.
@MainActor
internal final class NoteBannerView: NSView {
    internal enum Content: Equatable {
        case conflict
        /// The system's reason.
        case saveFailed(String)
    }

    internal let messageLabel = NSTextField(wrappingLabelWithString: "")
    internal let keepButton = NSButton(title: String(localized: "Keep My Edits"), target: nil, action: nil)
    internal let useFileButton = NSButton(title: String(localized: "Use the File"), target: nil, action: nil)
    internal let retryButton = NSButton(title: String(localized: "Try Again"), target: nil, action: nil)
    /// Called with true to keep the unsaved edits, with false to take the file's text.
    internal var onResolve: (Bool) -> Void = { _ in }
    /// Called to save the note again.
    internal var onRetry: () -> Void = {}

    internal init() {
        super.init(frame: .zero)
        self.keepButton.target = self
        self.keepButton.action = #selector(self.keepEdits(_:))
        self.useFileButton.target = self
        self.useFileButton.action = #selector(self.useFile(_:))
        self.retryButton.target = self
        self.retryButton.action = #selector(self.retry(_:))
        let stack = NSStackView(views: [self.messageLabel, self.useFileButton, self.keepButton, self.retryButton])
        stack.orientation = .horizontal
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.messageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.addSubview(stack)
        self.wantsLayer = true
        self.layer?.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.2).cgColor
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.topAnchor),
            stack.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: self.trailingAnchor)
        ])
        self.show(nil)
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// Shows what is wrong with its choices, or hides the banner.
    internal func show(_ content: Content?) -> Void {
        self.isHidden = content == nil
        self.keepButton.isHidden = content != .conflict
        self.useFileButton.isHidden = content != .conflict
        self.retryButton.isHidden = content == .conflict
        if case .saveFailed(let reason) = content {
            self.messageLabel.stringValue = String(localized: "Internote couldn't save this note. \(reason)")
        }
        else {
            self.messageLabel.stringValue = String(localized: "This note changed on disk while you were editing it.")
        }
    }

    @objc internal func keepEdits(_ sender: Any?) -> Void {
        self.onResolve(true)
    }

    @objc internal func useFile(_ sender: Any?) -> Void {
        self.onResolve(false)
    }

    @objc internal func retry(_ sender: Any?) -> Void {
        self.onRetry()
    }
}

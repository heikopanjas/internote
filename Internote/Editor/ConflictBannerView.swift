import AppKit

/// The banner above an open note whose file changed on disk while it had unsaved edits. Phase B6 places it above the editor.
@MainActor
internal final class ConflictBannerView: NSView {
    internal let messageLabel = NSTextField(
        wrappingLabelWithString: String(localized: "This note changed on disk while you were editing it."))
    internal let keepButton = NSButton(title: String(localized: "Keep My Edits"), target: nil, action: nil)
    internal let useFileButton = NSButton(title: String(localized: "Use the File"), target: nil, action: nil)
    /// Called with true to keep the unsaved edits, with false to take the file's text.
    internal var onResolve: (Bool) -> Void = { _ in }

    internal init() {
        super.init(frame: .zero)
        self.keepButton.target = self
        self.keepButton.action = #selector(self.keepEdits(_:))
        self.useFileButton.target = self
        self.useFileButton.action = #selector(self.useFile(_:))
        let stack = NSStackView(views: [self.messageLabel, self.useFileButton, self.keepButton])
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
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    @objc internal func keepEdits(_ sender: Any?) -> Void {
        self.onResolve(true)
    }

    @objc internal func useFile(_ sender: Any?) -> Void {
        self.onResolve(false)
    }
}

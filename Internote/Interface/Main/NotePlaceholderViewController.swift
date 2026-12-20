import AppKit

/// The editor pane until the editor exists: the selected note's title, or a hint when none is selected.
@MainActor
internal final class NotePlaceholderViewController: NSViewController {
    internal let label = NSTextField(labelWithString: "")

    override internal func loadView() {
        self.label.textColor = .secondaryLabelColor
        self.label.alignment = .center
        self.label.translatesAutoresizingMaskIntoConstraints = false
        let view = NSView()
        view.addSubview(self.label)
        NSLayoutConstraint.activate([
            self.label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            self.label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        self.view = view
        self.show(nil)
    }

    internal func show(_ note: NoteSummary?) -> Void {
        _ = self.view
        self.label.font = note == nil ? NSFont.systemFont(ofSize: NSFont.systemFontSize) : ReadingFont.font(size: ReadingFont.inputSize)
        self.label.stringValue = note?.title ?? String(localized: "No Note Selected")
    }
}

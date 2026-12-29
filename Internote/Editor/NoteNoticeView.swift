import AppKit

/// A short message over the top of a note's text, which goes away by itself. It takes no clicks and doesn't move the text.
@MainActor
internal final class NoteNoticeView: NSVisualEffectView {
    private static let padding = NSSize(width: 14, height: 7)

    internal let label = NSTextField(labelWithString: "")
    /// How long a message stays; a seam for tests, like the next one.
    internal var duration: Duration = .seconds(5)
    internal var announce: @MainActor (String) -> Void = NSAccessibility.announce
    private var hiding: Task<Void, Never>?

    internal init() {
        super.init(frame: .zero)
        self.material = .popover
        self.state = .active
        self.wantsLayer = true
        self.layer?.cornerRadius = 10
        self.layer?.borderWidth = 0.5
        self.layer?.borderColor = NSColor.separatorColor.cgColor
        self.isHidden = true
        self.label.lineBreakMode = .byTruncatingMiddle
        self.label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.label.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.label)
        NSLayoutConstraint.activate([
            self.label.topAnchor.constraint(equalTo: self.topAnchor, constant: Self.padding.height),
            self.label.bottomAnchor.constraint(equalTo: self.bottomAnchor, constant: -Self.padding.height),
            self.label.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.padding.width),
            self.label.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -Self.padding.width)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// Clicks go to the text below.
    override internal func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    internal func show(_ message: String) -> Void {
        self.label.stringValue = message
        self.isHidden = false
        self.announce(message)
        self.hiding?.cancel()
        let duration = self.duration
        self.hiding = Task { [weak self] in
            try? await Task.sleep(for: duration)
            if Task.isCancelled == false {
                self?.hide()
            }
        }
    }

    internal func hide() -> Void {
        self.isHidden = true
    }
}

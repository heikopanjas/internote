import AppKit

/// The hairline below a title bar.
@MainActor
internal final class TitleBarSeparatorView: NSView {
    internal var tone = PaperTone.white {
        didSet {
            self.needsDisplay = true
        }
    }

    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.backgroundColor = self.tone.hairline.cgColor
    }
}

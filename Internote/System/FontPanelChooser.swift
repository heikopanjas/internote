import AppKit

/// The system's Fonts window. `AppDelegate.validModesForFontPanel(_:)` says which parts of it show.
@MainActor
internal final class FontPanelChooser: NSObject, FontChoosing, NSFontChanging {
    private let manager = NSFontManager.shared
    /// The font the window's changes apply to; nil while it is closed.
    private var font: NSFont?
    private var onChange: ((NSFont) -> Void)?

    internal func show(_ font: NSFont, onChange: @escaping (NSFont) -> Void) -> Void {
        self.onChange = onChange
        self.font = font
        // Changes come here, never to the text view with the focus.
        self.manager.target = self
        self.manager.setSelectedFont(font, isMultiple: false)
        self.manager.orderFrontFontPanel(nil)
    }

    internal func follow(_ font: NSFont) -> Void {
        if self.font != nil, self.font != font {
            self.font = font
            self.manager.setSelectedFont(font, isMultiple: false)
        }
    }

    internal func close() -> Void {
        guard self.font != nil else {
            return
        }
        self.font = nil
        self.onChange = nil
        self.manager.target = nil
        NSFontPanel.shared.orderOut(nil)
    }

    internal func changeFont(_ sender: NSFontManager?) {
        if let font = self.font {
            let changed = self.manager.convert(font)
            self.font = changed
            self.onChange?(changed)
        }
    }
}

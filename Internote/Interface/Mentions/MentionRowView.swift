import AppKit

/// A row of the picker, whose selection looks active although the list never has the focus.
@MainActor
internal final class MentionRowView: NSTableRowView {
    override internal var isEmphasized: Bool {
        get {
            return true
        }
        set {}
    }

    override internal func drawSelection(in dirtyRect: NSRect) {
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: self.bounds, xRadius: 5, yRadius: 5).fill()
    }
}

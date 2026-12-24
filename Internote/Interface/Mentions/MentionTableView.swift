import AppKit

/// The picker's list: its window never becomes key, so a click must count although the window isn't.
@MainActor
internal final class MentionTableView: NSTableView {
    override internal func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }
}

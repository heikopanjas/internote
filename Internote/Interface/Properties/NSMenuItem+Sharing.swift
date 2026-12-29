import AppKit

extension NSMenuItem {
    /// The sharing this item gives a note; nil for the one that takes it away.
    internal var sharing: NoteSharing? {
        return (self.representedObject as? String).flatMap(NoteSharing.init(rawValue:))
    }
}

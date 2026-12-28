import AppKit

extension NSMenuItem {
    /// The access this item gives a note; nil for the one that takes it away.
    internal var access: NoteAccess? {
        return (self.representedObject as? String).flatMap(NoteAccess.init(rawValue:))
    }
}

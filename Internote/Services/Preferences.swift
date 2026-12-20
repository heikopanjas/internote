import Foundation

/// The user's settings, stored in a key-value store. Values that are missing or of the wrong type read as the defaults.
/// KeyboardShortcuts stores the capture shortcut itself.
@MainActor
internal final class Preferences {
    internal enum Key: String, CaseIterable {
        case notesFolderBookmark
        case defaultCaptureContext
        case lastCaptureContext
    }

    private let store: any KeyValueStoring

    internal init(store: any KeyValueStoring) {
        self.store = store
    }

    /// Bookmark data of the notes folder, so a renamed or moved folder is still found. Nil until the user chooses a folder.
    internal var notesFolderBookmark: Data? {
        get {
            return self.store.object(forKey: Key.notesFolderBookmark.rawValue) as? Data
        }
        set {
            self.store.set(newValue, forKey: Key.notesFolderBookmark.rawValue)
        }
    }

    /// The context of the last saved capture, which new captures start in when no default context is set.
    internal var lastCaptureContext: String {
        get {
            return (self.store.object(forKey: Key.lastCaptureContext.rawValue) as? String) ?? ""
        }
        set {
            self.store.set(newValue, forKey: Key.lastCaptureContext.rawValue)
        }
    }

    /// The context that new captures start in. Empty means Inbox.
    internal var defaultCaptureContext: String {
        get {
            return (self.store.object(forKey: Key.defaultCaptureContext.rawValue) as? String) ?? ""
        }
        set {
            self.store.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Key.defaultCaptureContext.rawValue)
        }
    }
}

import AppKit

/// How the sharing of a note looks: a lock that is closed, open, or open with a warning.
extension NoteSharing {
    /// Room for the widest symbol.
    internal static let badgeSize = NSSize(width: 26, height: 22)

    internal var symbolName: String {
        switch self {
            case .public:
                return "lock.open"
            case .protected:
                return "lock.open.trianglebadge.exclamationmark"
            case .private:
                return "lock"
        }
    }

    internal var symbol: NSImage? {
        return NSImage(systemSymbolName: self.symbolName, accessibilityDescription: nil)
    }

    /// The choices for a note, the last one being to have none of its own. Each item knows its sharing (`NSMenuItem.sharing`).
    internal static func menuItems(target: AnyObject?, action: Selector) -> [NSMenuItem] {
        let choices = Self.allCases.map { sharing in
            let item = NSMenuItem(title: sharing.displayName, action: action, keyEquivalent: "")
            item.representedObject = sharing.rawValue
            item.image = sharing.symbol
            return item
        }
        let items = choices + [.separator(), NSMenuItem(title: String(localized: "Use Default"), action: action, keyEquivalent: "")]
        for item in items {
            item.target = target
        }
        return items
    }
}

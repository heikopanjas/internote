import AppKit

/// How an access looks: a lock that is closed, open, or open with a warning.
extension NoteAccess {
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

    /// The choices for a note, the last one being to have none of its own. Each item knows its access (`NSMenuItem.access`).
    internal static func menuItems(target: AnyObject?, action: Selector) -> [NSMenuItem] {
        let choices = Self.allCases.map { access in
            let item = NSMenuItem(title: access.displayName, action: action, keyEquivalent: "")
            item.representedObject = access.rawValue
            item.image = access.symbol
            return item
        }
        let items = choices + [.separator(), NSMenuItem(title: String(localized: "Use Default"), action: action, keyEquivalent: "")]
        for item in items {
            item.target = target
        }
        return items
    }
}

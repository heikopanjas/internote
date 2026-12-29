import AppKit

extension NSImage {
    /// A symbol of the system, or else of the asset catalog, which has those that macOS 15 lacks.
    internal static func symbol(_ name: String, accessibilityDescription: String? = nil) -> NSImage? {
        if let symbol = NSImage(systemSymbolName: name, accessibilityDescription: accessibilityDescription) {
            return symbol
        }
        // A copy, since the named image is shared.
        let symbol = NSImage(named: name)?.copy() as? NSImage
        symbol?.accessibilityDescription = accessibilityDescription
        return symbol
    }
}

import AppKit
import IntertextCore

/// What the text shows in place of a list item's bullet or checkbox: the value of `NoteStyler.listMarkerAttribute` on the
/// character it replaces. The text itself keeps the org source.
internal enum ListMarker: Hashable {
    case bullet(String)
    /// A checkbox: its shape's system symbol, the mark in it, and its size as a factor of the text's.
    case checkbox(shape: String, mark: String?, scale: CGFloat)

    /// How large a mark is in a shape the system has no symbol for with that mark.
    private static let markScale: CGFloat = 0.55

    /// The system symbol of a checkbox state's mark; nil for an open one.
    internal static func mark(_ state: CheckboxState) -> String? {
        switch state {
            case .unchecked:
                return nil
            case .checked:
                return "checkmark"
            case .partial:
                return "minus"
        }
    }

    /// The marker as one character with the look of the text it stands in.
    @MainActor
    internal func string(attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        switch self {
            case .bullet(let character):
                return NSAttributedString(string: character, attributes: attributes)
            case .checkbox(let shape, let mark, let scale):
                let font = (attributes[.font] as? NSFont) ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
                let attachment = NSTextAttachment()
                if let image = Self.image(shape: shape, mark: mark, size: font.pointSize * scale) {
                    attachment.image = image
                    // Centered on the capital letters beside it.
                    attachment.bounds = NSRect(x: 0, y: (font.capHeight - image.size.height) / 2, width: image.size.width, height: image.size.height)
                }
                let string = NSMutableAttributedString(attachment: attachment)
                string.addAttributes(attributes, range: NSRange(location: 0, length: string.length))
                return string
        }
    }

    /// A checkbox in the accent color. Not every system has every shape with every mark, such as `checkmark.app`, which macOS 15
    /// lacks; the mark is then drawn into the empty shape.
    @MainActor
    internal static func image(shape: String, mark: String?, size: CGFloat) -> NSImage? {
        guard let mark = mark else {
            return Self.symbol(shape, size: size, weight: .regular)
        }
        if let whole = Self.symbol("\(mark).\(shape)", size: size, weight: .regular) {
            return whole
        }
        guard let outline = Self.symbol(shape, size: size, weight: .regular), let sign = Self.symbol(mark, size: size * Self.markScale, weight: .semibold) else {
            return nil
        }
        // Drawn anew each time, so the accent color follows the appearance.
        return NSImage(size: outline.size, flipped: false) { bounds in
            outline.draw(in: bounds)
            // A bubble's tail is below its middle.
            let middle = outline.alignmentRect.midY + (shape == "bubble" ? bounds.height * 0.06 : 0)
            sign.draw(at: NSPoint(x: outline.alignmentRect.midX - sign.alignmentRect.midX, y: middle - sign.alignmentRect.midY), from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
    }

    @MainActor
    private static func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: size, weight: weight).applying(NSImage.SymbolConfiguration(paletteColors: [.controlAccentColor]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
    }
}

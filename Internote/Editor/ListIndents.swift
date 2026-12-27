import AppKit

/// The widths of list markers, so the lines of an item can line up. They are measured on the styled text as it is drawn: hidden characters
/// have no width, and drawn bullets and checkboxes have that of their symbols. Every marker, such as `- [ ]`, is measured once per depth.
@MainActor
internal final class ListIndents {
    private var markers: [String: CGFloat] = [:]
    private var spaces: [NSFont: CGFloat] = [:]

    internal func width(ofMarker range: NSRange, in text: NSMutableAttributedString, depth: Int) -> CGFloat {
        let key = "\(depth) \(text.mutableString.substring(with: range))"
        if let width = self.markers[key] {
            return width
        }
        let width = Self.width(ListMarker.shown(in: text, range: range) ?? text.attributedSubstring(from: range))
        self.markers[key] = width
        return width
    }

    internal func width(ofSpaceIn font: NSFont) -> CGFloat {
        if let width = self.spaces[font] {
            return width
        }
        let width = Self.width(NSAttributedString(string: " ", attributes: [.font: font]))
        self.spaces[font] = width
        return width
    }

    /// Unlike an attributed string's own size, this counts spaces at the end. Core Text knows nothing of attachments, whose own width counts.
    private static func width(_ string: NSAttributedString) -> CGFloat {
        let letters = NSMutableAttributedString(attributedString: string)
        var symbols: CGFloat = 0
        string.enumerateAttribute(.attachment, in: NSRange(location: 0, length: string.length), options: .reverse) { value, range, _ in
            if let attachment = value as? NSTextAttachment {
                symbols += attachment.bounds.width
                letters.deleteCharacters(in: range)
            }
        }
        return symbols + CTLineGetTypographicBounds(CTLineCreateWithAttributedString(letters), nil, nil, nil)
    }
}

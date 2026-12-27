import Foundation

/// Replacements at several places of a text that are made together, and where a place in the text is afterwards.
internal struct SourceEdits {
    /// In the order of the text, without overlaps.
    private let edits: [(range: NSRange, replacement: String)]

    internal init(_ edits: [(range: NSRange, replacement: String)]) {
        self.edits = edits.sorted { $0.range.location < $1.range.location }
    }

    internal func applied(to text: NSString) -> NSString {
        let result = NSMutableString(string: text)
        for edit in self.edits.reversed() {
            result.replaceCharacters(in: edit.range, with: edit.replacement)
        }
        return result
    }

    /// A place in replaced text stays as far in as the new text allows; one right after it stays after it.
    private func location(of location: Int) -> Int {
        var shift = 0
        for edit in self.edits where edit.range.location < location || edit.range.upperBound == location {
            let length = (edit.replacement as NSString).length
            shift += edit.range.upperBound <= location ? length - edit.range.length : min(edit.range.location + length - location, 0)
        }
        return location + shift
    }

    internal func range(of range: NSRange) -> NSRange {
        let start = self.location(of: range.location)
        return NSRange(location: start, length: self.location(of: range.upperBound) - start)
    }
}

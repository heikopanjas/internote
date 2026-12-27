import Foundation

/// What turns one text into another.
internal enum TextDifference {
    /// The range of `old` to replace, and its replacement, to turn it into `new`: everything between their common start and
    /// end. Surrogate pairs stay whole.
    internal static func between(_ old: NSString, and new: NSString) -> (range: NSRange, replacement: String) {
        let limit = min(old.length, new.length)
        var prefix = 0
        while prefix < limit, old.character(at: prefix) == new.character(at: prefix) {
            prefix += 1
        }
        if prefix > 0, UTF16.isLeadSurrogate(old.character(at: prefix - 1)) == true {
            prefix -= 1
        }
        var suffix = 0
        while suffix < limit - prefix, old.character(at: old.length - 1 - suffix) == new.character(at: new.length - 1 - suffix) {
            suffix += 1
        }
        if suffix > 0, UTF16.isTrailSurrogate(old.character(at: old.length - suffix)) == true {
            suffix -= 1
        }
        let replacement = new.substring(with: NSRange(location: prefix, length: new.length - prefix - suffix))
        return (NSRange(location: prefix, length: old.length - prefix - suffix), replacement)
    }

    /// Where a location of `old` is in `new`. A tick changes a counter or a parent above it too, so the text between them is replaced
    /// though it stays the same; as long as the lines stay as many, a location keeps its line and its place in it. Otherwise one in the
    /// replaced text moves to its end.
    internal static func place(of location: Int, from old: NSString, to new: NSString) -> Int {
        let (range, replacement) = Self.between(old, and: new)
        guard location > range.location else {
            return location
        }
        guard location < range.upperBound else {
            return location + new.length - old.length
        }
        let oldLines = old.substring(with: range).components(separatedBy: "\n")
        let newLines = replacement.components(separatedBy: "\n")
        guard oldLines.count == newLines.count, oldLines.count > 1 else {
            return range.location + (replacement as NSString).length
        }
        var oldStart = range.location
        var newStart = range.location
        var line = 0
        while location > oldStart + oldLines[line].utf16.count {
            oldStart += oldLines[line].utf16.count + 1
            newStart += newLines[line].utf16.count + 1
            line += 1
        }
        return newStart + Self.place(of: location - oldStart, from: oldLines[line] as NSString, to: newLines[line] as NSString)
    }
}

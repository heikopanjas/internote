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
}

import IntertextText

extension Sequence<TextReplacement> {
    /// Where the text at `offset` is after these replacements of one edit; nil when it was replaced itself, so what is there now is
    /// something else. Text of the same length put in its place counts as the same, such as a ticked checkbox.
    internal func mapped(_ offset: Int) -> Int? {
        var result = offset
        for replacement in self {
            let range = replacement.range
            let delta = replacement.text.utf8.count - range.count
            if range.upperBound <= offset {
                result += delta
            }
            else if range.lowerBound < offset || (range.lowerBound == offset && delta != 0) {
                return nil
            }
        }
        return result
    }
}

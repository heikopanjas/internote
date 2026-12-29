import AppKit

extension NSMutableAttributedString {
    internal func remove(_ characters: IndexSet) -> Void {
        for range in characters.rangeView.reversed() {
            self.deleteCharacters(in: NSRange(location: range.lowerBound, length: range.count))
        }
    }
}

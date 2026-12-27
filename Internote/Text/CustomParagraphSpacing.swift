/// Paragraph spacing of the user's own, from the sheet for custom spacings, as fractions of the text size, so it grows with it.
internal struct CustomParagraphSpacing: Equatable, Sendable {
    internal var before: Double
    internal var after: Double

    internal init(before: Double, after: Double) {
        self.before = before
        self.after = after
    }

    /// The stored numbers; nil for others.
    internal init?(numbers: [Double]) {
        guard numbers.count == 2, numbers.allSatisfy(CustomLineSpacing.range.contains) == true else {
            return nil
        }
        self.init(before: numbers[0], after: numbers[1])
    }

    internal var numbers: [Double] {
        return [self.before, self.after]
    }
}

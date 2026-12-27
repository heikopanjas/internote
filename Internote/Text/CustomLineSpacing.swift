/// Line spacing of the user's own, from the sheet for custom spacings. All but the multiple are fractions of the text size, so they grow with it; zero means none.
internal struct CustomLineSpacing: Equatable, Sendable {
    /// A multiple of the font's line height.
    internal var multiple: Double
    internal var minimum = 0.0
    internal var maximum = 0.0
    /// The space between two lines.
    internal var between = 0.0

    internal static let range = 0.0 ... 20.0
    internal static let multiples = 0.5 ... 5.0

    internal init(multiple: Double, minimum: Double = 0, maximum: Double = 0, between: Double = 0) {
        self.multiple = multiple
        self.minimum = minimum
        self.maximum = maximum
        self.between = between
    }

    /// The stored numbers; nil for others.
    internal init?(numbers: [Double]) {
        guard numbers.count == 4, numbers.allSatisfy(Self.range.contains) == true else {
            return nil
        }
        self.init(multiple: numbers[0], minimum: numbers[1], maximum: numbers[2], between: numbers[3])
    }

    internal var numbers: [Double] {
        return [self.multiple, self.minimum, self.maximum, self.between]
    }
}

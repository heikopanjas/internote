/// The bullet or number of a list item, with the counter that may follow a number, such as `-`, `2.`, or `5) [@5]`.
internal struct ListBullet: Equatable {
    /// Nil for a bullet.
    internal var number: Int?
    /// The bullet itself, or what follows the number: `.` or `)`.
    internal var sign: String
    /// The counter with the space before it, or nothing.
    internal var counter: String

    /// Nil for a number too large to count on.
    internal init?(_ source: String) {
        guard let match = source.wholeMatch(of: /(\d{0,9})([-+*.)])(.*)/) else {
            return nil
        }
        self.number = Int(match.1)
        self.sign = String(match.2)
        self.counter = String(match.3)
    }

    internal var source: String {
        return (self.number.map { "\($0)" } ?? "") + self.sign + self.counter
    }

    /// What the counter sets the number to.
    internal var counted: Int? {
        return self.counter.firstMatch(of: /\d{1,9}/).flatMap { Int($0.output) }
    }

    /// Takes the look of the item before it, but keeps a counter as long as there is a number.
    internal func like(_ other: ListBullet) -> ListBullet {
        var bullet = self
        bullet.number = other.number
        bullet.sign = other.sign
        bullet.counter = other.number == nil ? "" : self.counter
        return bullet
    }
}

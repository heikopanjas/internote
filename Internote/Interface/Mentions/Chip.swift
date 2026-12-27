/// What a chip shows: something that belongs to a note or a message and can be taken away.
internal struct Chip: Equatable {
    /// An SF Symbol.
    internal let symbol: String
    internal let name: String
    internal var isRemovable = true
    internal var toolTip: String?
}

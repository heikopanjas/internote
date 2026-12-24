/// A context or tag with the number of notes that have it.
internal struct NameCount: Equatable, Sendable {
    internal let name: String
    internal let count: Int

    /// What the name is compared by.
    internal var key: String {
        return Mention.key(self.name)
    }
}

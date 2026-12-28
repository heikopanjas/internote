/// What the model gets for a link: what it leads to, or why that can't be read.
internal struct LinkResult: Equatable, Sendable {
    internal let text: String
    internal var isError = false
}

/// A link a model wants to read, as the user is asked about it.
internal enum LinkRequest: Equatable, Sendable {
    /// Another note, by its title.
    case note(String)
    case page(WebAddress)
}

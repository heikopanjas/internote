/// The state of a checklist item or TODO heading, as the index stores it.
internal enum TodoState: Int64, Sendable {
    case open = 0
    case done = 1
    /// A parent checkbox with some children checked.
    case partial = 2
}

/// Which notes a list shows: the sidebar selection.
internal enum NoteFilter: Equatable, Hashable, Sendable {
    /// The deleted notes; no other filter selects them.
    internal static let trash = NoteFilter.context(NoteTrash.key)

    case all
    /// Notes without a context.
    case inbox
    /// Notes in the context, or with the tag, ignoring case; the sidebar names them by their key, so its rows stay the same
    /// when another spelling is shown.
    case context(String)
    case tag(String)
    /// Notes with open checklist items or TODO headings.
    case openTodos
}

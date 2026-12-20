/// Which notes a list shows: the sidebar selection.
internal enum NoteFilter: Equatable, Hashable, Sendable {
    case all
    /// Notes without a context.
    case inbox
    case context(String)
    case tag(String)
    /// Notes with open checklist items or TODO headings.
    case openTodos
}

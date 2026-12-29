/// What the link field offers to link to.
internal enum LinkChoice: Equatable {
    /// A web or mail address, as a link needs it.
    case address(String)
    case note(NoteSummary)
    /// A heading of a note.
    case heading(NoteHeading, in: NoteSummary)

    /// The text of the link unless there is one already; nil for an address, which shows itself.
    internal var title: String? {
        switch self {
            case .address:
                return nil
            case .note(let note):
                return note.title
            case .heading(let heading, _):
                return heading.title
        }
    }
}

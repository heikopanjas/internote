/// What a note has besides its text. The order is the popup's.
internal enum NoteProperty: String, CaseIterable, Sendable {
    case sharing
    /// The contexts and tags.
    case mentions
    case created
    case modified
    case file
    case size

    /// As a label before a value.
    internal var label: String {
        switch self {
            case .sharing:
                return String(localized: "Sharing:")
            case .mentions:
                return String(localized: "Contexts and Tags:")
            case .created:
                return String(localized: "Created:")
            case .modified:
                return String(localized: "Modified:")
            case .file:
                return String(localized: "File:")
            case .size:
                return String(localized: "Size:")
        }
    }
}

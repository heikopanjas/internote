/// Where the interface shows a note's sharing.
internal enum SharingPlace: String, CaseIterable, Sendable {
    /// In the popup for properties.
    case popup
    /// Beside the notes in the sidebar that have a sharing of their own.
    case sidebar
    /// At the upper right of the note, beside its title.
    case note

    internal var displayName: String {
        switch self {
            case .popup:
                return String(localized: "In the properties popup")
            case .sidebar:
                return String(localized: "In the sidebar")
            case .note:
                return String(localized: "At the upper right of the note")
        }
    }
}

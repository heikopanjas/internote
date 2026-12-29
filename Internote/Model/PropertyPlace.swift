/// Where a property of a note shows. It always shows somewhere: a tag that was typed, for one, leaves the text for the chips.
internal enum PropertyPlace: String, CaseIterable, Sendable {
    /// In the popup for properties.
    case popup
    /// Around the note's title.
    case header
    case both

    internal var isInHeader: Bool {
        return self != .popup
    }

    internal var isInPopup: Bool {
        return self != .header
    }

    internal var displayName: String {
        switch self {
            case .popup:
                return String(localized: "In the popup")
            case .header:
                return String(localized: "In the note header")
            case .both:
                return String(localized: "In both")
        }
    }
}

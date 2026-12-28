/// Whether a note may go to an AI model, as its property `ACCESS` says. From the least strict to the strictest.
internal enum NoteAccess: String, CaseIterable, Comparable, Sendable {
    /// It may be sent.
    case `public`
    /// The user is asked before it is sent.
    case protected
    /// It is never sent.
    case `private`

    internal static let property = "ACCESS"

    /// What a note's source says; nil without the property. A value that isn't known counts as private, and of several the strictest: it
    /// was written to protect the note.
    internal init?(source: String) {
        let values = NoteProperties.values(of: Self.property, in: source).map { NoteAccess(rawValue: $0.lowercased()) ?? .private }
        guard let strictest = values.max() else {
            return nil
        }
        self = strictest
    }

    internal static func < (left: NoteAccess, right: NoteAccess) -> Bool {
        return left.strictness < right.strictness
    }

    private var strictness: Int {
        switch self {
            case .public:
                return 0
            case .protected:
                return 1
            case .private:
                return 2
        }
    }

    internal var displayName: String {
        switch self {
            case .public:
                return String(localized: "Public")
            case .protected:
                return String(localized: "Protected")
            case .private:
                return String(localized: "Private")
        }
    }
}

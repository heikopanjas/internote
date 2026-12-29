import IntertextText

/// Whether a note may leave Internote, as its keyword `INTERNOTE_SHARING` says, from the least strict to the strictest. Everything that
/// sends notes somewhere has to respect it; today only AI queries do.
internal enum NoteSharing: String, CaseIterable, Comparable, Sendable {
    /// It may be sent.
    case `public`
    /// The user is asked before it is sent.
    case protected
    /// It is never sent.
    case `private`

    internal static let keyword = NoteKeywords.prefix + "SHARING"

    /// What a note's source says; nil without the keyword. A value that isn't known counts as private, and of several the strictest: it
    /// was written to protect the note.
    internal init?(source: String) {
        let values = NoteKeywords.values(of: Self.keyword, in: source).map { NoteSharing(rawValue: $0.lowercased()) ?? .private }
        guard let strictest = values.max() else {
            return nil
        }
        self = strictest
    }

    /// The edits that give a note this sharing, or take its own away for nil.
    internal static func setting(_ sharing: NoteSharing?, in source: String) -> [TextReplacement] {
        return NoteKeywords.setting(Self.keyword, to: sharing?.rawValue, in: source)
    }

    internal static func < (left: NoteSharing, right: NoteSharing) -> Bool {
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

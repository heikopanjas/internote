/// How the interface shows the sharing of notes.
internal struct SharingDisplay: Equatable, Sendable {
    internal static let standardPlaces: Set<SharingPlace> = [.popup]

    /// What counts for notes without a sharing of their own.
    internal var standard = NoteSharing.protected
    internal var places = SharingDisplay.standardPlaces
}

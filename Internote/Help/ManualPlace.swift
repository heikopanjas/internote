/// A page of the manual and where the user was in it, to come back to.
internal struct ManualPlace: Identifiable, Equatable {
    /// The page.
    internal let id: String
    /// The first line on the screen; nil at the top.
    internal var scroll: ScrollPlace?
}
